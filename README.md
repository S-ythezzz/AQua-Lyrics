# AQua Lyrics

**A Quality Lyrics Player.**

A music player that comes with built-in lyrics search, timed to the song. Use it as a personal library for your own songs, with lyrics in many languages: the original writing on one line and the pronunciation in English letters (romaji and the like) under it.

Built with Flutter, with a small Rust library for Japanese readings. Windows is the supported platform today; the code also contains an Android project that has not been built or tested yet.

## Contents

- [Features](#features)
- [Install](#install)
- [How to use it](#how-to-use-it)
- [Keyboard controls](#keyboard-controls)
- [Where lyrics come from](#where-lyrics-come-from)
- [Privacy](#privacy)
- [Build from source](#build-from-source)
- [Project layout](#project-layout)
- [Known limits](#known-limits)
- [Credits and rights](#credits-and-rights)

## Features

**Playing**
- Plays the common audio formats (MP3, M4A, FLAC, WAV, OGG, Opus, AAC and more) through libmpv.
- Shuffle and repeat (off, all, this song). Shuffled, every song plays once before any returns, and a song never comes back within 10 songs of its last play.
- Songs follow each other without closing the sound device, so there is no stutter at the start of a song, Bluetooth headphones included.
- Volume, mute, seek bar, previous and next, media keys, full screen.

**Lyrics**
- Finds timed lyrics online and shows the previous, current and next line, or the whole song.
- Original writing plus pronunciation for Japanese, Korean and other languages.
- Japanese readings are worked out word by word and corrected with romaji that people uploaded for the song. Kana is always read as written, and uploads that look machine-made are ignored.
- Fix a line's timing or words with a right click; move all timing for audio with an intro; search other lyrics by hand; paste or type your own.

**Library**
- Add files or a whole folder (subfolders included), search, sort, edit song details.
- Select many songs to remove or add to a playlist; create, rename and delete playlists.
- Removing a song never deletes the audio file.

**Looks (Customize panel)**
- Light, dark or follow the device; six accent colours or one taken from the playing song.
- Plain, glow or blurred-cover background; cover and lyrics, lyrics only or cover only.
- Rounded, square or spinning-vinyl cover; lyrics text size, alignment, and whether the original, the pronunciation and the highlight show.
- Compact song list; library hidden or on the right; start in full screen.
- Everything is remembered between runs.

## Install

### Windows, no installer needed (portable)

`AQuaLyrics-portable.exe` is a self-extracting archive. It does not install anything into Windows.

1. Run `AQuaLyrics-portable.exe` and choose a folder, for example `C:\Apps`.
2. Open `aqua_lyrics.exe` in the new `AQua Lyrics` folder. Pin it to the taskbar or make a shortcut if you like.
3. To remove it, delete that folder. Your library and saved lyrics are kept apart (see [Where your data lives](#where-your-data-lives)).

Needs 64-bit Windows 10 or 11. The Microsoft runtime files are included.

The portable file is not stored in this repository. Build it yourself (see [Build from source](#build-from-source)) or download it from the project's Releases page if one is published. Windows may warn about an unknown publisher, because the file is not signed.

### Android

Not available yet. The Android project exists in `android/` but has never been built. A build needs the Android SDK; see [Build from source](#build-from-source).

### iPhone and Mac

Not supported. Building for Apple devices needs a Mac.

## How to use it

### 1. Add your songs

Press the **+** button at the top of the library (or `Ctrl + O`) and choose:

- **Choose files**: pick one or many audio files.
- **Add a whole folder**: adds every audio file in the folder and its subfolders.

Songs you already have are skipped. Titles and artists come from the file's tags; correct them with the **⋮** menu on a song, **Edit details**.

### 2. Play

Click a song to play it. The bar at the bottom has shuffle, previous, play or pause, next and repeat, with the seek bar under them and volume at the right. Press the play button with nothing loaded to start your library.

- **Shuffle** is lit when on. Press `S` too.
- **Repeat** cycles off, all, and this song. Press `R` too.
- Playing a song while searching continues through the whole list, not just the search results.

### 3. Read the lyrics

Lyrics are looked up when a song starts. Timed lyrics scroll with the music; click a line to jump to it. Under each line is its pronunciation.

If nothing is found, the lyrics area offers **Try again** (when the service could not be reached), **Search online** and **Add lyrics**.

### 4. Fix lyrics that are wrong

| To fix | Do this |
| --- | --- |
| One line is early or late | Right-click it (or long-press on a phone) while you hear it sung, then **This line starts at …** or **This and later lines start at …** |
| A word or its pronunciation | Right-click the line, **Edit words and pronunciation** |
| Everything is off because of an intro | **⋮** next to the title, **Fix timing**, then press **First line starts now** when singing begins |
| The wrong lyrics were found | **⋮**, **Search lyrics online**, open a result to preview it, then **Use these lyrics** |
| Nothing was found, or you want your own | The pencil button, **Edit lyrics**: add, edit, insert and delete lines, or paste a whole song |
| Start over | **⋮**, **Delete saved lyrics**: your edits for that song are discarded and the lyrics are looked up again |

Edits are saved per song. A saved copy is used before anything online, so later lookups never overwrite your fixes.

### 5. Playlists

In the library, press **New playlist**, then open a song's **⋮** menu and choose **Add to playlist**. Use the checklist button to select many songs at once to add or remove them together.

### 6. Customize

Press the sliders button in the bottom bar (the **Customize** tab on a phone) to change the look. Changes apply at once. **Reset** puts the look back as it came.

### Where your data lives

| What | Where |
| --- | --- |
| Library and playlists | `%APPDATA%\com.example\AQua Lyrics\library.json` |
| Your look and playback choices | `%APPDATA%\com.example\AQua Lyrics\settings.json` |
| Saved lyrics | `%APPDATA%\com.example\AQua Lyrics\lyrics\` |

Copy that folder to keep or move your library. Audio files are never copied or changed; if you move an audio file, add it again.

## Keyboard controls

Press `F1` in the app for this list.

| Key | Does |
| --- | --- |
| `Space` or `K` | Play or pause |
| `←` `→` | Back or forward 5 seconds |
| `Ctrl` + `←` `→` | Previous or next song |
| `↑` `↓` | Volume |
| `M` | Mute |
| `S` | Shuffle on or off |
| `R` | Repeat: off, all, this song |
| `Ctrl + O` | Add songs |
| `Ctrl + F` | Search the library |
| `F11` | Full screen on or off |
| `Esc` | Leave the search box |
| `Ctrl + A`, `Delete`, `Esc` | While selecting: all, remove, stop |
| Media keys | Play, previous, next (window must be active) |

The keys are left alone while you type, or while a dialog or another page is open.

## Where lyrics come from

For each song, the first of these that has timed lyrics wins; untimed lyrics are the fallback:

1. Your saved copy.
2. A `.lrc` file beside the audio file with the same name.
3. Lyrics stored in the file's tags.
4. [LRCLIB](https://lrclib.net) and NetEase Cloud Music. Where several uploads of a song agree, the timing follows the majority.

Pronunciation: Japanese is read with a dictionary (Lindera, IPADIC), then replaced by romaji people uploaded for the song where it matches the line; common sung readings (今 "ima", 身体 "karada", 月火水木金 "getsu ka sui moku kin") are listed in `rust/src/sung.rs`. Korean is converted by built-in rules. Chinese has no automatic pronunciation yet.

## Privacy

Only the song's title and artist are sent, to `lrclib.net` and `music.163.com`, when lyrics are looked up. Nothing else leaves your computer. The NetEase addresses are public but undocumented, so they may stop working; a song that neither service has must be pasted into the editor.

## Build from source

### What you need

- Windows 10 or 11, 64-bit, with **Developer Mode** turned on (Settings, For developers), which Flutter needs for plugins.
- [Flutter](https://docs.flutter.dev/get-started/install/windows/desktop) 3.50 or newer, with Visual Studio's **Desktop development with C++** workload.
- [Rust](https://rustup.rs) (stable).
- Optional: [7-Zip](https://www.7-zip.org) to make the portable file.
- Optional: `flutter_rust_bridge_codegen` 2.13.0 (`cargo install flutter_rust_bridge_codegen --version 2.13.0`), only if you change the Rust API in `rust/src/api/`.

Keep the project in a folder whose path has no `!`, which Flutter cannot build from.

### Run and build

```powershell
git clone <this-repository-url> aqua-lyrics
cd aqua-lyrics
flutter pub get
flutter run -d windows
```

The first build compiles the Rust library and takes several minutes; later ones are quick.

A release build:

```powershell
flutter build windows --release
```

The app is then `build\windows\x64\runner\Release\aqua_lyrics.exe`. The whole `Release` folder is the app: copy it as a unit.

### Make the portable file

1. Copy the `Release` folder to a new folder named `AQua Lyrics`, and add `msvcp140.dll`, `vcruntime140.dll` and `vcruntime140_1.dll` from Visual Studio's `VC\Redist\MSVC\<version>\x64\Microsoft.VC145.CRT` folder.
2. Copy `7z.sfx` from your 7-Zip folder, and give the copy the app's icon:

   ```powershell
   python tool\sfx_icon.py aqua.sfx windows\runner\resources\app_icon.ico
   ```
3. Pack the folder with that copy as the extractor:

   ```powershell
   & "C:\Program Files\7-Zip\7z.exe" a -sfx"aqua.sfx" -mx=7 AQuaLyrics-portable.exe ".\AQua Lyrics"
   ```

### Android (untested)

Install Android Studio or the command-line Android SDK, accept its licences (`flutter doctor --android-licenses`), then:

```powershell
flutter build apk --release
```

Copy `build\app\outputs\flutter-apk\app-release.apk` to the phone and open it; Android asks once to allow installing from outside the Play Store. Expect to fix things: this has never been run.

### Tests

```powershell
flutter analyze
flutter test
cd rust
cargo test
```

## Project layout

| Path | What is there |
| --- | --- |
| `lib/` | The Dart app: screens, player, library, lyrics sources and settings |
| `lib/engine.dart` | The audio engine (libmpv through media_kit) |
| `lib/play_queue.dart` | Next, previous, shuffle and repeat |
| `lib/romaji.dart`, `lib/romanize.dart` | Matching uploaded romaji to lines; kana and Hangul pronunciation |
| `rust/` | Japanese word splitting and readings (`api/japanese.rs`, `sung.rs`) |
| `windows/` | The Windows shell, including the full-screen control |
| `android/` | The Android project (untested) |
| `rust_builder/` | Glue that builds the Rust library with the app |
| `tool/sfx_icon.py` | Gives the portable extractor the app icon |
| `test/` | Dart tests |

The Dart package and Rust library are still named `auto_lyrics_player`, the app's first name.

## Known limits

- Songs often sing a kanji differently from the dictionary; where nobody uploaded romaji, fix those lines by hand.
- Chinese has no automatic pronunciation, and Korean sound changes beyond consonant linking are not applied.
- No background or lock-screen controls on phones.
- There is no automatic update; install a new version over the old one.
- Pronunciation was never matched against the audio: an experiment doing so was not reliable enough.

## Credits and rights

- Lyrics belong to their authors and are fetched for personal use only. Do not redistribute them.
- Built on Flutter, [media_kit](https://github.com/media-kit/media-kit) (libmpv), [Lindera](https://github.com/lindera/lindera) with the IPADIC dictionary, and [flutter_rust_bridge](https://github.com/fzyzcjy/flutter_rust_bridge).
- The app icon and the optional cover character (`assets/icon.png`) are fan artwork of a character, supplied by the author for personal use. The rights stay with the original artist and the character's rights holders. Replace the picture before sharing or redistributing the app.
- No licence has been chosen for the code yet, so by default all rights are reserved.
