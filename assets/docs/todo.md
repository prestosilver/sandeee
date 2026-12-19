# SandEEE task list

> This is sorted by priority, please keep it that way :wink:.

List priority goes Bugs->Fixes->Todo

Though this is listed by priority, I do order by difficulty aswell. My logic has alwasy been along the lines of "Why waist the time fixing one big bug when you can fix 20 small ones while internally fixing the big one". If an issue/task is stopped ill take a break and get it done when I know I can schmoove through it. For a list organized by date/implementation order see [The release checklist](release_checklist.md).

## Known Bugs

These are fixes for behaviours that are implemented wrong.

- [X] Editor selection color wrong
- [X] Back button works in web when no history exists
- [X] !!!!144hz bs
- [X] Editor selection acts really weird
- [X] Window IDs limit at 255, but game keeps making windows
- [X] Scroll bars aren't scrolling
- [X] Steamtool item id is not labeled right
- [X] Keyboard localization is screwed
- [X] Steam web crashes game on unknown page
- [X] Possible crash on email VM calls
- [X] Web slighty cuts off paragraphs
- [X] Wth is up with popups!!
- [X] ~~Disks files are unordered everywhere, sort on save~~ Fixed with new system
- [X] ~~Crash doesnt save sometimes~~ Fixed with new system
- [ ] Windows get mouse move event when covered.
- [ ] Wordwrap in console
- [ ] VMS don't stop on crash, meaning they can lag the crash state.
- [ ] Audio keeps playing on logout, or in other cases where it should stop.
- [ ] Restoring and installing a disk drops frames
- [ ] Task manager can fullscreen and renders wrong
- [ ] Steam in web can lag the game
- [ ] Steam upload can lag game
- [ ] Notification text can cut off
- [ ] _*_meta files should not copy to disk on install
- [ ] Game logs in headless mode.
- [ ] Web threads crash on windows
  - [X] Fix on windows
  - [ ] Add tests
  - [ ] Wine only
- [ ] Debug builds on windows dont end on close

## Minor non bug fixes

These are tasks that dont fix existing behaviour, but improve accessibility for any demographic (Including everyone).

- [X] Error when web content type is not either "application/octet-stream" or "text/eeedocument"
- [X] Unify double click
- [X] Switch to proper versioning everywhere
- [X] Fix random mem leak on tests
- [X] Recheck changelog items
- [X] Separate build for demo bc different appids!
- [X] Auto fix capitalization in changelog gen
- [X] Crash on settings reload, need reinit hashmap
- [ ] Remove pseudo files
  - [ ] Add new syscalls
  - [ ] Copy old system behaviour to new
  - [ ] Remove old system
  - [ ] Fix broken libs
- [ ] New disk system
  - [ ] Initial impl (Started)
  - [ ] Switch APIs (Started)
  - ~~Pseudo files~~
  - [ ] Old disk upgrading
- [ ] Add actual pickers to settings ui
- [ ] Control the dithering, and crt of the shader separately
- [ ] Accessibility wizard
  - [ ] In BootEEE
  - [ ] On first boot
- [ ] Task bar sucks
  - [ ] Switch to new UI
  - [ ] Overflow support
  - [ ] Dedicated time area
- [ ] Windowed mode
  - [X] Cli arg
  - [ ] BIOS setting
- [ ] Consistent color parsing
  - [ ] Design new format
- [ ] <=> in font should not connect at all
- ~~All buttons should look disabled when disabled~~ (In new ui)
- [ ] Workshop item SandEEE version tags
  - [ ] On upload
  - [ ] Check in browser, tag "Unsupported" on mismatch
- [ ] Translation system
  - [ ] Asset files
  - [ ] In game text
- [ ] Show load progress on web
- [ ] SandEEE install disk cli flags
- [ ] Steam tool transfer from demo.
- [ ] Crash screen should display relative paths

## Refactor todo

These are tasks that only affect the codebase.

- [X] zig build upload_itch_release
- [X] Zig 0.16
- [X] Move runSandEEE to a subfolder somewhere (in repo)
- [X] Github actions doesnt test `-Dsteam=on`
- [X] Remove anyerror
- [X] Move embed files inside build.zig
- [X] Reorganize shaders
- [X] Zig 0.17
- [X] Get compile working on windows for streamlined testing
- [ ] Breakout UI for consistency!!!
  - [ ] ui namespace
    - [X] Basics
    - [X] Labels
    - [X] Buttons
    - [X] Images
    - [X] Check Boxes
        - [X] Rendering/Sizing
        - [X] Clicking
    - [X] Scroll elements
        - [X] Rendering/Sizing
        - [X] Events
    - [ ] Themes
        - [X] Structure
        - [ ] Switching
        - [ ] IO File Interface 
    - [ ] Input boxes
      - [X] Impl
      - [X] Password mode
      - [ ] Directory filters
    - [ ] Item menu
      - [ ] List view
      - [ ] Icon view
    - [ ] Dropdowns
    - [ ] Canvases
    - [ ] Console
    - [ ] Throbber
    - [ ] Creation macro
      - [X] Impl
      - [ ] Sprites
  - [ ] switch apps
    - [X] Welcome (To test new UI)
      - [X] Test
      - [X] Macro
    - [ ] Make UI window wrapper
    - [ ] Updater
    - [ ] Email
      - [X] Login screen
      - [ ] List screen
      - [ ] View screen
    - [ ] Web
      - [ ] Bar
      - [ ] Webview
    - [ ] App launcher
    - [ ] Cmd
    - [ ] Editor
    - [ ] Files
    - [ ] Settings
    - [ ] Popups
  - [ ] switch game UI
    - [ ] bar
    - [ ] desktop icons
    - [ ] start menu
- [X] Magic number cleanup
  - [X] Colors
  - [X] ~~Sizes~~ Included in ui
- [ ] Remove duplicated assets from ase files
  - [X] ASE parser
  - [ ] Automatically export [icon.ico](../../content/images/icon.ico)
  - [X] Automatically export in game assets
  - [ ] Create .zig files from images with position data
  - [ ] Create theme docs from images according to [meta.md](meta.md)
  - [ ] Font from ASE
    - [ ] Move ASE format parser to a lib
    - [ ] Label chars
- [ ] Add tests for files
- [ ] Automatically deploy to gh pages
  - [X] Deploy
  - [X] Combine www into repo
  - [X] Add new generation
  - [X] Release tags
  - [ ] Update debug builds to go to /alpha endpoint as homepage
    - [X] Impl
    - [X] Fix paths
    - [ ] rename /alpha to /nightly for consistency
- [ ] zig test should check www for dead links
- [ ] zig test should check that browser doesnt immediately crash
- [ ] Add consistent id+iota type utility
- [ ] Rework popups to be owned by windows instead of state
- [ ] Cleanup web building
  - [ ] Move `assets/web/public` eee format stuff to `content/web`, and manually add to build
  - [ ] Dont push .ase files
  - [ ] Make testing depend on a seperate tmp dir that has generated downloads pages and things
- [ ] Separate build for debug bc different appids!
- [ ] Better changelog generation
  - [ ] zig build steam_changelog
  - [ ] zig build itch_changelog

## General todo

These are tasks that include adding new features to the game, or arent covered by the other two lists.

- [X] New partial disk scripted recovery system
- [X] Double check wording in demo emails
- [X] Workshop previews
- [X] EDS Background color
- [X] Fix program names and versions
  - [X] Merge BootEEE
  - [X] Breakout other versions to `strings.zig`
- [ ] New audio system
  - [X] Switch to zaudio
  - [X] Remove openal bindings
  - [X] Remove openal dlls
  - [ ] new io entries for `new`, `play`, and `destroy`
  - [ ] Tag vm with sources to free
- [ ] New email system
- [X] Add joe disk image
- [ ] Sys 255 impl
  - [ ] File encrypted flag
  - [ ] Rsa/Rc4 decide on how itll work.
- [ ] Recovery image encryption
- [ ] Switch to EEEch
  - [ ] Ascii to EEEch text converter
  - [ ] Converter will also use translations
- [ ] Workshop favorites
  - [X] Show in list
  - [ ] Dedicated list
- [ ] Add an about SandEEE app with creator credits
- [ ] Figure out music
  - [ ] Trevor?
- [ ] Video file format

## Bad idea bin

This here is scope creep central, anti ideas if you may. They problaby should never be added (unless noted otherwise), hence why there are no check boxes.

- Replace BootEEE with a .eep
  - Syscall for loading a disk
  - Syscall for installing a disk
  - Syscall for listing disks
- Windowed headless mode
  - Requires removal of dependence on the global graphics instance & global spritebatch
- Multi monitor support
  - Same reasoning as Windowed headless mode, if thats added this can be too
- Discord RPC support
- Mascott
  - Crt monitor pixar lamp with cat memes
- Make main state machine comptime polymorphic to avoid that layer of indirection.
- Switch to wio as a window library
- Give vms multi window support
- changelog.html generation & link
- Macos support
  - need a xcode license
  - Honestly, if the game does well and I somehow make enough money from it to afford this it wont be hard to add.
- Android support
  - Touch input
  - Android build target (problaby already been done, but hard)
  - Update google play dev account info (Problaby wont happen)
  - This is the same deal as macos, if theres a demand and I can afford it Ill support it.
- Mic input
  - Yeah would be nice since I have an audio file format
  - ~~Need a way to stream from a pseudofile, maybe change the length with write.~~
    - Not anymore
- Metabyte file system
