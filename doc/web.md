# Share talks on the web

A browser build is a folder of static files. Anyone who can download it can inspect the code and assets. Remove private notes, answers and media from the copy you intend to publish.

## One talk

Set a short `description` in the talk's pubspec. Run this from the talks folder, substituting the final address.

```sh
presentor build relay web --url https://example.org/talks/relay/
```

Serve the contents of `build/apps/relay/web` at that address with a static host over HTTPS. Keep the directory structure. Opening `index.html` as a local file can block scripts and audio.

* `--url` supplies the absolute address for link previews. It does not upload anything. Check the title, description and `preview.png`. If the first slide could not be drawn, fix the build warning and rebuild.
* The default relative base lets the page live in a subfolder. Use the trailing slash. Check that the host serves WebAssembly as `application/wasm`.
* Copy the address as you present. `#4` opens slide four and `#4.2` its second step. In a picker with several talks the name comes first, for example `#walking-time/4.2`.

For phones, check the page upright and sideways. A `Deck` scales a 1920 by 1080 picture by default. To lay out the words for the available space, use `designSize: null` and test narrow screens. Use [video assets](video.md) for a web talk. A desktop file path cannot play in a browser.

## Presenter tab

1. Open the public page in a desktop browser. Interact with the slide to permit audio. Check **A** and the mixer. A browser can keep audio silent until a click or key press.
2. Press **P** on the slides. Allow popups for this site if needed. The slide tab opens a linked presenter view. Keep the slides open. A separately pasted link starts a different session.
3. Move the presenter view to your own screen. Put the slides on the projector and press **F** there. The browser only controls its own screen. Arrange the two windows yourself.
4. Advance from each side. Check notes, Back, return, ink and any quiz scores before the show. Test custom controls in both tabs. Give custom actions a stable `PresenterAction` id. Use [`TakeSignals`](takes.md#record-an-interaction) to share the live values they change. Each tab runs the animation itself.

The tabs communicate locally through `BroadcastChannel`. The presenter tab needs a browser with that facility and a device with more than touch input. A remote viewer follows their own copy. Keep Studio editing and recording on desktop.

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
dart run tool/build_site.dart build/site presentor_tour starlink --url https://example.org/talks/
```

Use a new or empty destination. This creates a card per talk and a folder per build. For a custom front page pass `--landing <folder>` with an `index.html` containing `<!-- talks -->` where the cards belong.
