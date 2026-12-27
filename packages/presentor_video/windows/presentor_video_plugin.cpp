#include "presentor_video/presentor_video_plugin_c_api.h"

#include "rgba.h"

#include <flutter/method_channel.h>
#include <flutter/plugin_registrar_windows.h>
#include <flutter/standard_method_codec.h>
#include <dxgiformat.h>
#include <mfapi.h>
#include <mferror.h>
#include <mfmediaengine.h>
#include <wincodec.h>
#include <wrl.h>

#include <atomic>
#include <cmath>
#include <memory>
#include <mutex>
#include <string>
#include <unordered_map>
#include <vector>

namespace {

using Microsoft::WRL::ComPtr;
using Value = flutter::EncodableValue;
using List = flutter::EncodableList;

class MediaFoundation {
 public:
  ~MediaFoundation() {
    if (started_) shutdown_();
    if (library_) FreeLibrary(library_);
  }

  HRESULT Start() {
    if (started_) return S_OK;
    if (!library_) {
      library_ = LoadLibraryExW(L"mfplat.dll", nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
      if (!library_) return HRESULT_FROM_WIN32(ERROR_MOD_NOT_FOUND);
      startup_ = reinterpret_cast<decltype(startup_)>(GetProcAddress(library_, "MFStartup"));
      shutdown_ = reinterpret_cast<decltype(shutdown_)>(GetProcAddress(library_, "MFShutdown"));
      create_ = reinterpret_cast<decltype(create_)>(GetProcAddress(library_, "MFCreateAttributes"));
    }
    if (!startup_ || !shutdown_ || !create_) return HRESULT_FROM_WIN32(ERROR_PROC_NOT_FOUND);
    HRESULT hr = startup_(MF_VERSION, MFSTARTUP_FULL);
    started_ = SUCCEEDED(hr);
    return hr;
  }

  HRESULT CreateAttributes(IMFAttributes** attributes) {
    return create_(attributes, 2);
  }

 private:
  HMODULE library_ = nullptr;
  decltype(&MFStartup) startup_ = nullptr;
  decltype(&MFShutdown) shutdown_ = nullptr;
  decltype(&MFCreateAttributes) create_ = nullptr;
  bool started_ = false;
};

class Events final : public Microsoft::WRL::RuntimeClass<
                         Microsoft::WRL::RuntimeClassFlags<Microsoft::WRL::ClassicCom>,
                         IMFMediaEngineNotify> {
 public:
  std::atomic<HRESULT> error{S_OK};

  HRESULT STDMETHODCALLTYPE EventNotify(DWORD event, DWORD_PTR data,
                                         DWORD detail) override {
    if (event == MF_MEDIA_ENGINE_EVENT_NOTIFYSTABLESTATE) {
      SetEvent(reinterpret_cast<HANDLE>(data));
    } else if (event == MF_MEDIA_ENGINE_EVENT_ERROR) {
      HRESULT hr = static_cast<HRESULT>(detail);
      error = FAILED(hr) ? hr : E_FAIL;
    }
    return S_OK;
  }
};

struct Frame {
  std::vector<uint8_t> bytes;
  FlutterDesktopPixelBuffer pixels{};
  std::mutex mutex;

  const FlutterDesktopPixelBuffer* Acquire() {
    mutex.lock();
    if (pixels.buffer) return &pixels;
    mutex.unlock();
    return nullptr;
  }

  HRESULT Copy(IWICBitmap* bitmap, DWORD width, DWORD height) {
    ComPtr<IWICBitmapLock> read;
    HRESULT hr = bitmap->Lock(nullptr, WICBitmapLockRead, &read);
    if (FAILED(hr)) return hr;
    UINT stride;
    hr = read->GetStride(&stride);
    if (FAILED(hr)) return hr;
    UINT size;
    BYTE* source;
    hr = read->GetDataPointer(&size, &source);
    if (FAILED(hr)) return hr;
    const size_t row = static_cast<size_t>(width) * 4;
    if (!source || stride < row || size < (height - 1ULL) * stride + row) return E_FAIL;
    std::lock_guard<std::mutex> lock(mutex);
    bytes.resize(row * height);
    for (size_t y = 0; y < height; ++y) {
      CopyOpaqueRgba(source + y * stride, bytes.data() + y * row, width);
    }
    pixels = {bytes.data(), width, height,
              [](void* context) { static_cast<Frame*>(context)->mutex.unlock(); },
              this};
    return S_OK;
  }
};

class Player {
 public:
  explicit Player(flutter::TextureRegistrar* textures) : textures_(textures) {}
  ~Player() {
    if (engine_) engine_->Shutdown();
    if (id >= 0) textures_->UnregisterTexture(id, [texture = texture_]() {});
  }

  int64_t id = -1;

  HRESULT Open(MediaFoundation& media, const std::string& uri) {
    if (!events_ || !textures_) return E_FAIL;
    ComPtr<IMFAttributes> attributes;
    HRESULT hr = media.CreateAttributes(&attributes);
    if (FAILED(hr)) return hr;
    hr = attributes->SetUnknown(MF_MEDIA_ENGINE_CALLBACK, events_.Get());
    if (FAILED(hr)) return hr;
    hr = attributes->SetUINT32(MF_MEDIA_ENGINE_VIDEO_OUTPUT_FORMAT,
                               DXGI_FORMAT_B8G8R8A8_UNORM);
    if (FAILED(hr)) return hr;
    ComPtr<IMFMediaEngineClassFactory> factory;
    hr = CoCreateInstance(CLSID_MFMediaEngineClassFactory, nullptr,
                          CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory));
    if (FAILED(hr)) return hr;
    hr = factory->CreateInstance(0, attributes.Get(), &engine_);
    if (FAILED(hr)) return hr;
    id = textures_->RegisterTexture(texture_.get());
    if (id < 0) return E_FAIL;
    const int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS,
                                         uri.c_str(), -1, nullptr, 0);
    if (size <= 1) return E_INVALIDARG;
    BSTR source = SysAllocStringLen(nullptr, size - 1);
    if (!source) return E_OUTOFMEMORY;
    MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, uri.c_str(), -1, source, size);
    hr = engine_->SetSource(source);
    SysFreeString(source);
    return hr;
  }

  HRESULT Command(const std::string& method, const Value& value, Value* reply) {
    if (FAILED(events_->error.load())) return events_->error.load();
    if (method == "frame") return Poll(reply);
    if (method == "play") return engine_->Play();
    if (method == "pause") return engine_->Pause();
    if (method == "loop") return engine_->SetLoop(std::get<bool>(value));
    if (method == "volume") return engine_->SetVolume(std::get<double>(value));
    if (method == "speed") return engine_->SetPlaybackRate(std::get<double>(value));
    if (method == "seek") return engine_->SetCurrentTime(std::get<double>(value));
    return E_INVALIDARG;
  }

 private:
  HRESULT Prepare() {
    HRESULT hr = engine_->GetNativeVideoSize(&width_, &height_);
    if (FAILED(hr)) return hr;
    if (!width_ || !height_ || width_ > 8192 || height_ > 8192) return E_INVALIDARG;
    ComPtr<IWICImagingFactory> factory;
    hr = CoCreateInstance(CLSID_WICImagingFactory, nullptr,
                          CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&factory));
    if (FAILED(hr)) return hr;
    return factory->CreateBitmap(width_, height_, GUID_WICPixelFormat32bppBGRA,
                                 WICBitmapCacheOnLoad, &bitmap_);
  }

  HRESULT Poll(Value* reply) {
    if (engine_->GetReadyState() < MF_MEDIA_ENGINE_READY_HAVE_CURRENT_DATA) {
      return S_FALSE;
    }
    const double duration = engine_->GetDuration();
    const double position = engine_->GetCurrentTime();
    if (!std::isfinite(duration) || !std::isfinite(position)) return S_FALSE;
    const bool first = !bitmap_;
    if (first) {
      HRESULT hr = Prepare();
      if (FAILED(hr)) return hr;
    }
    LONGLONG timestamp;
    if (first || engine_->OnVideoStreamTick(&timestamp) == S_OK) {
      RECT bounds{0, 0, static_cast<LONG>(width_), static_cast<LONG>(height_)};
      MFVideoNormalizedRect source{0, 0, 1, 1};
      MFARGB black{0, 0, 0, 255};
      HRESULT hr = engine_->TransferVideoFrame(bitmap_.Get(), &source, &bounds, &black);
      if (FAILED(hr)) return hr;
      hr = frame_->Copy(bitmap_.Get(), width_, height_);
      if (FAILED(hr)) return hr;
      textures_->MarkTextureFrameAvailable(id);
    }
    *reply = Value(List{Value(position), Value(engine_->IsEnded() != FALSE),
                        Value(static_cast<int>(width_)), Value(static_cast<int>(height_)),
                        Value(duration)});
    return S_OK;
  }

  flutter::TextureRegistrar* textures_;
  ComPtr<Events> events_ = Microsoft::WRL::Make<Events>();
  ComPtr<IMFMediaEngine> engine_;
  ComPtr<IWICBitmap> bitmap_;
  DWORD width_ = 0;
  DWORD height_ = 0;
  std::shared_ptr<Frame> frame_ = std::make_shared<Frame>();
  std::shared_ptr<flutter::TextureVariant> texture_ =
      std::make_shared<flutter::TextureVariant>(flutter::PixelBufferTexture(
          [frame = frame_](size_t, size_t) { return frame->Acquire(); }));
};

class VideoPlugin final : public flutter::Plugin {
 public:
  explicit VideoPlugin(flutter::PluginRegistrarWindows* registrar)
      : registrar_(registrar),
        channel_(registrar->messenger(), "presentor/video",
                 &flutter::StandardMethodCodec::GetInstance()) {
    channel_.SetMethodCallHandler([this](const auto& call, auto result) {
      if (call.method_name() == "init") {
        players_.clear();
        result->Success();
        return;
      }
      const auto* args = call.arguments() ? std::get_if<List>(call.arguments()) : nullptr;
      if (!args || args->size() != 2) {
        result->Error("invalid_request", "Expected an identifier and a value.");
        return;
      }
      Value reply;
      HRESULT hr = Handle(call.method_name(), args->at(0), args->at(1), &reply);
      if (hr == HRESULT_FROM_WIN32(ERROR_MOD_NOT_FOUND) ||
          hr == HRESULT_FROM_WIN32(ERROR_PROC_NOT_FOUND) || hr == REGDB_E_CLASSNOTREG) {
        result->Error("cannot_play", "Media Foundation is unavailable. Install the "
                                     "Windows Media Feature Pack to play video.");
        return;
      }
      if (FAILED(hr)) {
        result->Error("cannot_play", "Media Foundation " + call.method_name() +
                                      " failed with " + std::to_string(hr));
        return;
      }
      result->Success(reply);
    });
  }

  ~VideoPlugin() override {
    channel_.SetMethodCallHandler(nullptr);
    players_.clear();
  }

 private:
  HRESULT Handle(const std::string& method, const Value& target, const Value& value,
                 Value* reply) {
    if (method == "open") {
      const auto& views = std::get<List>(target);
      bool has_window = false;
      for (const auto& view : views) {
        if (registrar_->GetViewById(view.LongValue())) {
          has_window = true;
          break;
        }
      }
      if (!has_window) return HRESULT_FROM_WIN32(ERROR_INVALID_WINDOW_HANDLE);
      HRESULT hr = media_.Start();
      if (FAILED(hr)) return hr;
      auto player = std::make_unique<Player>(registrar_->texture_registrar());
      hr = player->Open(media_, std::get<std::string>(value));
      if (FAILED(hr)) return hr;
      *reply = Value(player->id);
      players_.emplace(player->id, std::move(player));
      return S_OK;
    }
    const auto id = target.LongValue();
    if (method == "dispose") {
      players_.erase(id);
      return S_OK;
    }
    auto it = players_.find(id);
    if (it == players_.end()) return E_HANDLE;
    return it->second->Command(method, value, reply);
  }

  flutter::PluginRegistrarWindows* registrar_;
  flutter::MethodChannel<Value> channel_;
  MediaFoundation media_;
  std::unordered_map<int64_t, std::unique_ptr<Player>> players_;
};

}

void PresentorVideoPluginCApiRegisterWithRegistrar(
    FlutterDesktopPluginRegistrarRef registrar) {
  auto* windows = flutter::PluginRegistrarManager::GetInstance()
                      ->GetRegistrar<flutter::PluginRegistrarWindows>(registrar);
  windows->AddPlugin(std::make_unique<VideoPlugin>(windows));
}
