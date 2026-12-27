# Share talks on the web

A browser build is a folder of static files. Anyone who can download it can inspect the code and assets. Remove private notes, answers and media from the copy you intend to publish.

## One talk

Set a short `description` in the talk's pubspec. For sound, install FFmpeg on the build computer. It converts the audio to MP3. Run this from the talks folder with the final address.

```sh
presentor build relay web --url https://example.org/talks/relay/
```

The CLI chooses the output folder. Serve the contents of `build/apps/relay/web` at that address with a static host over HTTPS. Keep the directory structure. Opening `index.html` as a local file can block scripts and audio.

* `--url` supplies the absolute address for link previews. It does not upload anything. Check the title, description and `preview.png`. If the first slide could not be drawn, fix the build warning and rebuild.
* The default relative base lets the page live in a subfolder. Use the trailing slash. Check that the host serves WebAssembly as `application/wasm`.
* Copy the address as you present. `#4` opens slide four and `#4.2` its second step. In a picker with several talks use the package id, for example `#quiz_night/2.2`. Changing the title leaves that link intact.

Use the arrows, swipe or tap an edge to move unless the slide uses that tap. Check the page upright and sideways on a phone. A `Deck` scales a 1920 by 1080 picture by default. To lay out the words for the available space, use `designSize: null` and test narrow screens. Use [video assets](video.md) in a browser format such as H.264 MP4 or WebM for a web talk. A desktop file path cannot play in a browser.

## Presenter tab

1. Open the public page in a desktop browser. Sound starts enabled for a new visitor. The browser waits for a key or tap. The slides play the sound. The presenter tab stays silent. Press **A** to mute.
2. Press **P** on the slides. Allow popups for this site if needed. The slide tab opens a linked presenter view. Keep the slides open. A separately pasted link starts a different session.
3. Move the presenter view to your own screen. Put the slides on the projector and press **F** there. Arrange both windows yourself. The fullscreen button only appears where the browser supports it.
4. Advance from each side. Check notes, Back, return, ink and any quiz scores before the show. Test custom controls in both tabs. Give custom actions a stable `PresenterAction` id. Use [`TakeSignals`](takes.md#record-an-interaction) to share the live values they change. Each tab runs the animation itself.

The tabs communicate locally through `BroadcastChannel`. The presenter tab needs a browser with that facility and a device with more than touch input. A remote viewer follows their own copy. Keep Studio editing and recording on desktop.

* Press **P** again to close the presenter tab immediately. If the slides disappear, the presenter tab waits one minute for a reload before closing.
* When the slides reconnect, the presenter tab restores the position, clock, ink, blank screen, points and named signals. A running script stops at the reload. Its named signals keep their last values.
* The slides carry out presenter actions. Only custom signals listed in `TakeSignals` stay in sync. Use `isLocal: true` on a `PresenterAction` only for input that belongs to one tab, such as choosing what the next keystroke means.

The browser decodes a whole track at once. For a long score, use short pieces to limit memory use on phones.

## Publish a page of talks

For one picker with **every** talk in a trusted folder run `presentor build web`. Publish the contents of `build/apps/launcher/web` if your launcher is named `launcher`. Check the list for talks you did not intend to share.

For a **selected** set, build each talk separately. Place each web folder's contents under its own name, for example `relay/` and `walks/`. At their parent put an `index.html` like this.

```html
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Talks</title>
<h1>Talks</h1>
<ul>
  <li><a href="relay/">Passing the baton</a></li>
  <li><a href="walks/">Walking time</a></li>
</ul>
</html>
```

Upload that parent directory as one site. Check both links and refresh a link to a later step. On GitHub Pages include an empty `.nojekyll` at the site root.

### Build the example site

The [repository](https://github.com/gabber235/presentor/tree/presentor-v1.0.0) includes a script for decks **in that checkout**. In a shell with Bash, Flutter and the repository dependencies, run the following at its root.

```sh
dart run tool/build_site.dart build/site moon_thief traffic_jam fold_in_half --url https://example.org/talks/
```

Use a new or empty destination. Each of the [three examples](guide.md#example-talks) gets a card and a folder. To preview locally with Python, run `python3 -m http.server -d build/site` and open `http://localhost:8000/`. The build leaves publishing to you.

For a custom front page pass `--landing <folder>` with an `index.html` containing `<!-- talks -->` where the cards belong.
