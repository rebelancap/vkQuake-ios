# STATUS — vkQuake iOS

## Current state
Engine on upstream vkQuake **1.38.0** (`34ae0e8f`) with overlay 0001-0044 (41 patches) plus 4 SDL
patches. **Public release 1.3.0** (tag `v1.3.0`, build 62, 2026-12-15) is live on GitHub, the OTA
hub (https://goomba.tailc8f64e.ts.net/ota/vkquake/) and both SideStore sources. `main` =
`origin/main` = release. Next OTA dev build is 1.3.0.1. Local branch `vr-notes-private` holds the
unpushed VR docs. DECISIONS.md and MEASUREMENTS.md are gitignored (local-only).

## Last round (2026-12-15, later) — v1.3.0 released
- 1.2.4.1 loaded fine on Austin's iPhone; Austin asked for installed mods first (patch **0044**) and
  the release as 1.3.0. Sim scripts re-run on the release code, all pass (touchscroll 32, moddl 69,
  hwmouse, visionOS 2D/3D, vr-quick 34). One build served as both the OTA and the GitHub release,
  no Remote Console. Dispatch chain verified; all four source files list 1.3.0.
- Not checked on a physical headset before release: 3D and VR (present path was re-homed).

## Earlier round (2026-12-15) — upstream 1.38.0 synced and its features verified
- Rebase: upstream moved and split the engine sources (Quake/<subsystem>/), so all 37 patches were
  regenerated; build scripts derive sources from the oracle's compile_commands.json
  (scripts/engine-sources.sh). 0033's late brush-precache workaround deleted (upstream 35c98b09);
  the oracle joined q1.pieter.com:27500, which crashed the old client on join.
- New patches: **0041** mod browser over NSURLSession (upstream uses libcurl; also a 4 MB worker
  stack, background task, stage sweep); **0042** Mods/Levels lists on touch (no auto keyboard in
  Mods, clear of the Back/gear/console buttons, "Back: cancel"); **0043** no blocking reverse DNS
  on join (froze the app when the resolver stalled, 1.2.4 too).
- Shell: the engine config is now written when the scene deactivates. Before, in-game menu options
  were lost on a swipe-kill in every release.
- Verified on the sim: mod list, install, play, cancel, update (user files kept), kill mid-download,
  id1 return, alias clearing, autosave presets/10 s saves/persistence, ogre grenade light (pixel
  diff). Hell Knight projectile light NOT observed (same code path and flag).
- `r_indirect 2` (merged world draws) stays OFF on MoltenVK: it needs 768 samplers per stage,
  MoltenVK on the Mac reports 16. The iPhone/Vision Pro limit was not read.
- Regression: hwmouse, touchscroll 32, mpdl 33, moddl 69, dp7 14, issue5 19, visionOS 2D/3D,
  vr-quick 34 all pass. Mac timedemos 969/985/1090 frames; speed equals 1.37 within noise.
- Nothing ran on a physical device yet; 1.2.4.1 is for that.

## Earlier round (2026-12-09, later) — v1.2.4 released
- Austin tested 1.2.3.8 on device ("works well") and chose 1.2.4. Shipped: Drag Fire to Look
  (#10), hardware-mouse button ownership (#6, through 1.2.3.7), autoexec fov/gamma (#9),
  README FAQ. sim-verify.sh + sim-verify-hwmouse.sh PASS on the 1.2.4 sim build; OTA
  published (3-component version → public gate automatic, no Remote Console); both IPAs read
  1.2.4; release v1.2.4 created with notes build/notes-1.2.4.md; dispatch chain checked after.
- Program-wide: Austin wants Drag Fire to Look in the Quake 2/3/4 ports too; none has it.
  Queued at the top of Next steps in q2repro-ios/quake3e-ios/openQ4-ios STATUS.md
  (quake3e's STATUS.md is gitignored there — local note only).
- #6 and #10 can be closed by Austin (reporter on #6 quiet since 11-19).

## Earlier round (2026-12-09) — #10 Drag Fire to Look → dev build 1.2.3.8 for Austin
- New issue #10 (sykoskorp10n): touch play cannot aim while shooting. Implemented like Perfect
  Dark's D-113: in ios_touch.m touchesBegan, the finger landing on the button with ident
  "fire" also becomes `lookTouch` (if none) — drags turn the view, lift releases both. Settings
  > Touch: "Drag Fire to Look" (`fireDragLook`, default on). Shell-only change.
- Verified: sim build + scripts/sim-verify.sh content screenshot (overlay visible); real-finger
  drag cannot be injected on the sim → Austin tests on device. Published WITHOUT the public
  gate (dev build); served IPA == export, 1.2.3.8/59. #6 is quiet since 2026-11-19 (reporter's
  SideStore broke on an iPadOS beta); Austin may close it. Carry-over on the branch for 1.2.4:
  mouse work, #9 fix, README FAQ, #10.

## Earlier round (2026-11-11) — #6: reporter's 1.2.3.6 dump → 1.2.3.7 test build; #9 closed by reporter
- Reporter (iPadOS 27.2.1 now) on 1.2.3.6: another shooting loop. FACTS: the named Razer
  object b720 reports b1 ONLY at the same ms as its own b3 edges (5/5 in the dump); two of
  those say "down" while nobody presses fire (-30.070 with U b3, -26.962 with D b3) and it
  never releases → fire held -26.962 → -14.878 (next real click's release). First loop
  -32.062 → -27.044 was the nameless object's press released only by its removal. The UIKit
  pointer device 5200 was SILENT the whole dump (even lk=0); the dump lists the
  UITrackingElement window FIRST now → recognizer on vkq_key_window() likely on the wrong
  window.
- Fix (patch 0040): per-button CARRIER = object whose edge last moved the button; an edge from
  a non-carrier waits 20 ms (hwpending) and is dropped ('E') if the same object reports a
  different button inside the window; carrier edges apply immediately; removal clears
  carrier/pending. Shell: recognizer installed on EVERY scene window on each activation,
  `ptrrec=N` in the vkq_mouse iOS line.
- Verified: syntax checks OK; sim-verify-hwmouse.sh PASS (32 assertions incl. the exact
  -26.962 echo → `E`, no key press); ptrrec=1 on the sim; screenshots
  artifacts/sim/2026-11-11-ios-hwmouse-*; sim shut down. Published OTA_PUBLIC_GATE=1 (first
  attempt failed: notes 432 > 420 chars — IPAs were already exported, re-ran staging only);
  served IPA == export, 1.2.3.7/58, no Remote Console. Copy build/ota/vkQuake-1.2.3.7-iOS.ipa;
  reply build/reply-6-1.2.3.7.md (`<link>`).
- #9: reporter accepted the explanation and asked to close; `gh issue close` was DENIED by
  the permission classifier — Austin closes it (fov/gamma fix stays on the branch).
- Open: why 5200 went silent (window order vs iPadOS 27.2.1); the next dump's `ptrrec=` and
  any 5200 lines answer it. If the echo filter holds, this is the release candidate.

## Earlier round (2026-11-10) — #6: reporter's 1.2.3.5 dumps → 1.2.3.6 test build
- Same day, on the branch for the 1.2.4 train: README FAQ now says maps/mod content download
  from servers (bdb9d9e). **#9 (autoexec.cfg "not parsed")**: it IS executed by quake.rc; the
  iOS Settings page pushed `fov`/`gamma` after it every launch. Fixed: pushed only when the
  NSUserDefaults key exists (the cl_mapdownload rule); verified on the sim (autoexec `fov 103`
  / `gamma 0.77` survive). Reply draft build/reply-9.md — not posted yet. Not on the hub (ships
  with the next test build or the release).
- Reporter on 1.2.3.5: no firing loops, no missed clicks; occasional extra shot after the
  cooldown ("queued" rocket/grenade). Two dumps: EVERY `T` (recovered click) comes from
  dev=5200 (UIKit pointer) delivering a release 0.3–0.7 s late and alone after a normal click
  (e.g. `D/U fde0` at -25.463/-25.313, `U 5200` at -24.645 → `T b1`). The recovery rule from
  1.2.3.4 was the extra shot. Also: `lk=1` while playing — the pointer IS locked and UIKit
  pointer edges still arrive (often at the same instant as the GCMouse edge).
- Fix (patch 0040): recovered-click logic removed entirely (no `T`/`t`, no tap state, guard
  unchanged); `C` census stays. Nothing else changed from 1.2.3.5.
- Verified: syntax checks OK, sim-verify-hwmouse.sh PASS (26 assertions), screenshots
  artifacts/sim/2026-11-10-ios-hwmouse-*. Sim shut down. Published OTA_PUBLIC_GATE=1; served
  IPA == export, 1.2.3.6/57, no Remote Console. Copy: build/ota/vkQuake-1.2.3.6-iOS.ipa;
  reply: build/reply-6-1.2.3.6.md (`<link>`). Austin now posts replies via `gh issue comment`
  himself or asks me to (allowed since 2026-11-09).
- If 1.2.3.6 holds: merge `issue6-mouse-buttons` to main and release as 1.2.4 (Austin's call).

## Earlier round (2026-11-09) — #6: reporter's 1.2.3.4 dumps → 1.2.3.5 test build
- 2026-11-09 19:53 reporter on 1.2.3.5: NO firing loops, NO missed clicks. New: occasionally one
  extra shot after the cooldown following a rapid double click, no dump yet. Candidates: the
  recovered click (`T`, fires at release — consider removing it now that the UIKit route catches
  lost presses) or a late/lost release on one route. Decide from the next dump; ack drafted at
  build/reply-6-ack-1.2.3.5.md.
- Reporter on 1.2.3.4: (A) fire sometimes does not activate, (B) repeat firing in intense
  action. FACTS from the dumps: `C b4` precedes the nameless object's first `D` by 17 ms (the
  click that creates it IS caught — the 5 s gap theory is dead). In (B) `D b1 1cb0` at -64 s
  was never released by ANY object → stuck 34 s until `R 1cb0`; then two more nameless objects
  (27c0, 0c00) were created and removed WITHOUT ever sending a button event = clicks lost
  entirely in the GCMouse layer. The guard `G` cut a recovered tap after 25 ms (IN_Commands
  runs more than once per rendered frame).
- Fix: shell `VKQPointerButtonRecognizer` (window-level UIGestureRecognizer, indirect-pointer
  touches only, never recognizes) → `VKQ_PointerButtonEdge` (patch 0040) pushes D/U under
  pseudo id 0x50545200 ("UIKit pointer", dev=5200) into the same stream. SDL's own indirect
  path is gated on !SDL_HasMouse and the overlay filtered these touches, so every click iPadOS
  routed via UIKit (pointer not locked) was dropped. Also: `lk=` (VKQ_iOS_PointerLocked) per
  history line; guard skips buttons with a tap in flight; `vkq_fakehwmouse ptr <b> <0|1>`.
- Verified: syntax checks OK, sim-verify-hwmouse.sh PASS (30 assertions), recognizer install
  line seen in the sim's system log, screenshots artifacts/sim/2026-11-09-ios-hwmouse-*.
  Sim shut down. Published OTA_PUBLIC_GATE=1; served IPA == export, 1.2.3.5/56, no Remote
  Console. Copy: build/ota/vkQuake-1.2.3.5-iOS.ipa; reply: build/reply-6-1.2.3.5.md (`<link>`).
- Theory under test: the nameless 5-s-lifetime GCMouse is iPadOS's pointer pipeline, i.e. the
  pointer is NOT locked (or flickers) while playing; the `lk=` column and the reporter's answer
  ("is the round pointer visible in game?") decide it. If lk=1 throughout and clicks still
  vanish, the loss is inside GameController and nothing app-side can see it.
- Cost of the UIKit source: only ever active when the pointer is unlocked; a click seen by both
  sources is de-duplicated by the merge.

## Earlier round (2026-11-06, evening) — #6: reporter's 1.2.3.3 dump → 1.2.3.4 test build
- Reporter on 1.2.3.3: "unregistered clicks still happening" (no stuck fire mentioned, none in
  the dump). FACTS: `D b1 dda0`, `U b1 f300`, then 3 s later a LONE `U b1 dda0 key 0>0` = the
  swallowed click predicted last round (stale-pressed object sends only the release). Also:
  the nameless left-click object is removed exactly 5.0 s after its last event in all four
  observed cases (be70, 9290, dda0, f120) and re-created by a later click; "Magic Keyboard"
  polled L=1 for the whole 30 s although untouched.
- Fix (patch 0040): per-object own-state; a lone release from an object that still believed
  the button down, while nobody holds it, is played as a 50 ms click (log `T`/`t`) after a
  20 ms wait; cancelled if the same object changes another button within 30 ms (catch-up) or
  a real press arrives. History 64 lines; `C bN` logs GCMouse.mice count changes
  (shell `VKQ_iOS_MouseCount`).
- Verified: sync-overlay, syntax checks OK, sim-verify-hwmouse.sh PASS (24 assertions incl.
  recovered click and the catch-up negative), screenshots artifacts/sim/2026-11-06-ios-hwmouse-*.
  Sim shut down. Published OTA_PUBLIC_GATE=1; served IPA == export, 1.2.3.4/55, no Remote Console.
  Copy: build/ota/vkQuake-1.2.3.4-iOS.ipa; reply draft: build/reply-6-1.2.3.4.md (`<link>`).
- Known limits: the recovered click fires at RELEASE (late by the click length; a held fire
  becomes one shot). A phantom shot is possible if an object catches up alone. UNKNOWN whether
  the click that re-creates the nameless object after its 5 s timeout is lost (`C` lines will
  show). Four blind rounds: if 1.2.3.4 is not enough, stop patching blind — get an iPad +
  multi-interface mouse in hand, or try a non-GCMouse button source.

## Earlier round (2026-11-06, later) — #6: reporter's 1.2.3.2 dump → 1.2.3.3 test build
- Reporter (2.4 GHz dongle, no Bluetooth, not touching the trackpad; right button bound to
  forward and mostly held) pasted a 1.2.3.2 dump after another stuck fire. FACTS: 4 GCMouse
  objects — two "Razer DeathAdder V3 Pro" (6b50 active, 7180 silent), one with NO vendorName
  (afa0), and "Magic Keyboard". Nearly all LEFT clicks arrive on the nameless afa0; 6b50
  carries the right button and only some left edges (mostly at the instant b3 changes).
  Stuck = `D b1 afa0`, then `D b1 6b50` + `U b1 6b50`, afa0 silent until a `U` 4.8 s later.
  Name grouping put afa0 in its own group, so the union held the key. Both dumps read as ONE
  physical button stream whose edges are split across objects; merged newest-edge-wins gives
  a plausible click train in each. The trackpad theory is dead.
- Fix (patch 0040): ONE group for every hardware mouse object ("all mice"), newest edge wins.
- Verified: overlay re-synced (the first run hit a STALE overlay — build-sim.sh does not run
  sync-overlay.sh; run it after editing a patch), syntax checks OK, sim-verify-hwmouse.sh
  PASS (16 assertions, incl. the afa0/6b50 sequence), screenshot
  artifacts/sim/2026-11-06-ios-hwmouse-held.png. Sim shut down.
- Published OTA_PUBLIC_GATE=1; served IPA == export, 1.2.3.3/54, no Remote Console.
  Copy: build/ota/vkQuake-1.2.3.3-iOS.ipa; reply draft: build/reply-6-1.2.3.3.md (`<link>`).
- Known limit: an object left stale-pressed (afa0 after the handoff) fires NO event for the
  next press routed to it, so that one click is invisible to us (one swallowed click instead
  of 5 s of stuck fire). If the reporter still sees eaten clicks, the next step is a button
  source other than GCMouse pressedChangedHandler (needs a device to explore).

## Earlier round (2026-11-06) — #6: reporter's 1.2.3.1 history → 1.2.3.2 test build
- Reporter pasted `vkq_mouse` right after a stuck fire on 1.2.3.1. FACTS: the Razer
  DeathAdder V3 Pro is TWO GCMouse objects with the same name (3600 steady, both buttons,
  perfectly paired edges; a second one reporting ONLY b1, edges uncorrelated with 3600,
  re-created be70 → 9290 → 3060 in 10 s). Stuck = `D b1 be70`, then `U b1 3600`, be70 never
  releases and POLLS pressed (poll=01) until `R be70` 5 s later. So per-device OR (1.2.3.1)
  and the polled guard both hold the key. The SDL-race theory was not what bit them.
- UNKNOWN: whether be70/9290 were Razer objects or the Magic Keyboard trackpad (names of
  removed devices were not logged). One click at -7.2 s arrived ONLY on 9290.
- Fix (16d95fa, patch 0040): devices grouped by GCMouse.vendorName (shell
  `VKQ_iOS_MouseName`); within a group latest edge wins per button, per-button press owner,
  removal releases owned presses; guard counts polled only if the table agrees. History
  lines carry `gN`, groups listed with names. `vkq_fakehwmouse name <text>` stages groups.
- Verified: syntax checks OK; scripts/sim-verify-hwmouse.sh PASS (16 assertions incl. the
  reporter's exact sequence), artifacts/sim/2026-11-06-ios-hwmouse-held.png. Sim shut down.
- Published OTA_PUBLIC_GATE=1; served IPA == export, 1.2.3.2/53, no Remote Console.
  Copy: build/ota/vkQuake-1.2.3.2-iOS.ipa; reply draft: build/reply-6-1.2.3.2.md (`<link>`).
- Known limit: if the second stream is the TRACKPAD (different name → own group), 1.2.3.2
  does not help; next step would be "ignore trackpad buttons in game while a mouse is
  connected". If it is a Razer duplicate, its phantom presses can still fire a shot until
  the next release — then consider trusting only the object that reports all buttons.

## Previous round (2026-11-05) — #6 reopened by reporter: 1.2.3.1 test build (branch `issue6-mouse-buttons`)
- Reporter on 1.2.3: stuck fire "same regularity", NEW: some clicks ignored, fire feels laggy.
- Diagnosis (by reading, not reproduced — sim has no GCMouse): SDL's GCMouse button handlers
  run on a private dispatch queue per mouse and call SDL_SendMouseButton, which filters edges
  through unsynchronized per-source state in an array the main thread reallocs/memmoves
  (SDL_RemoveMouse on re-enumeration). Lost write → dropped release (stuck) or dropped next
  press (eaten click). The 1.2.3 guard released the ENGINE key only, leaving SDL's source
  "down" → SDL discarded the next press: that is the new eaten-click symptom.
- Fix (530566c): SDL patch 0004 pushes the raw edge (SDL_PushEvent, which=device) instead of
  SDL_SendMouseButton; patch 0040 rewritten + renamed `0040-ios-hardware-mouse-buttons`:
  per-device button table on the main thread (in_sdl.c IN_HwMouseButtonEvent /
  IN_HwMouseRemoved on SDL_EVENT_MOUSE_REMOVED), polled guard kept (6 frames) and now clears
  the table; `vkq_mouse` prints a 40-entry button history + one line per GCMouse;
  `vkq_fakehwmouse` test command. SDL rebuilt for ios / visionos / ios-sim deps.
- Verified: ios+vr syntax checks OK; scripts/sim-verify-hwmouse.sh PASS on iPhone Air lane 2
  (duplicate device, removal-while-held, next click not swallowed, stray up);
  artifacts/sim/2026-11-05-ios-hwmouse-held.png (e1m1, shells 25→21). Sim shut down.
- Published with OTA_PUBLIC_GATE=1 (no Remote Console); served IPA == export, 1.2.3.1/52.
  Attachable copy: build/ota/vkQuake-1.2.3.1-iOS.ipa; reply draft: build/reply-6-1.2.3.1.md
  (Austin uploads the IPA and posts; `<link>` placeholder). visionOS SDL sim deps NOT rebuilt.
- "Laggy fire" has no identified cause; nothing in the click→shot path changed. Wait for
  the reporter's vkq_mouse history if anything recurs.

## Previous round (2026-11-04 night) — #6: 1.2.2 console spam → v1.2.3 RELEASED
- Reporter on 1.2.2: "mouse button N released by the engine (the mouse never reported the
  release)" printed on EVERY mouse click (buttons 1 and 3). Cause: GCMouse's polled
  `pressed` flips on the HID thread; SDL's up event rides a handler block queued to the
  main runloop and lands a frame later, so patch 0040's first-frame reconcile beat SDL to
  every ordinary release and Con_Printf'd it.
- Fix (aa73db1, patch 0040 rewritten): per-button mismatch counter, release only after 6
  consecutive mismatched frames (~50 ms @120 / ~100 ms @60); Con_DPrintf (developer 1
  only). ios-syntax-check + vr-syntax-check OK; build-ios.sh green (device app built,
  not published). Sim cannot test a mouse. Reply drafted: build/reply-6-debug-spam.md.
- Austin: "move to 1.2.3 immediately with a comment". Done: plists 1.2.3/51 (9ef4b4f),
  build-visionos.sh + build-sim.sh, sim gate PASS on iPhone Air lane 2 (e1m1 content
  screenshot artifacts/sim/2026-11-04-ios-e1m1.png), publish-ota.sh (both IPAs 1.2.3/51,
  served == export), `gh release create v1.2.3` (build/notes-1.2.3.md), dispatch chain all
  success, live sources serve Quake 1.2.3 (iOS + visionOS), comment posted on #6. Sim shut
  down. Reporter has not yet confirmed on 1.2.3.

## Previous round (2026-11-04 evening) — v1.2.2 RELEASED
- Austin: "go 1.2.2". Plists → 1.2.2/50 (a757992), dp7 ff-merged into main, build-ios.sh +
  build-visionos.sh (both device libs rebuilt), publish-ota.sh (public, no gate), both IPAs
  verified 1.2.2/50 (reconcile line + render-scale strings present, no remoteConsole; iOS
  served == export), `gh release create v1.2.2` with build/notes-1.2.2.md. Chain: port
  workflow, all-ports and quake-ports repository_dispatch all success; live sources show
  Quake 1.2.2 (iOS + visionOS).
- NOT done: posting the issue replies / closing #6 and #8 — `gh issue comment/close` was
  denied by the permission classifier. Austin pastes build/reply-7-1.2.2.md (#7),
  build/reply-6-1.2.2.md (#6, then close), build/reply-8-1.2.2.md (#8, then close).
- Earlier in the round: reporter's 1.2.1.6 verdict (75% + 4x AA locks 120 Hz on the
  monitor); stuck-fire guard = patch 0040 (see Previous round below for the dead end).

## Previous round (2026-11-04 evening) — reporter's 1.2.1.6 verdict; stuck-fire guard (patch 0040); release prep
- Reporter on 1.2.1.6: 50% render scale only +10-15%; the cost is the 4x MSAA resolve on
  the 2x canvas — **75% + 4x AA locks 120 Hz** (their chosen setting). Finished the whole
  campaign. New: fire occasionally sticks on until the next click (not reproducible by
  them). Pointer lock: Infuse's old screen-blanking = the legacy second-UIScreen model.
- Stuck fire: first diagnosis (menu/console mouse filter drops the release) was WRONG —
  the filter passes button events; a sim A/B (held key across togglemenu) could not
  reproduce; those patches/test deleted. Real candidate: GCMouse churn (pastes show
  mice=4→3 in game): SDL nils handlers + SDL_RemoveMouse drops the source with no
  synthesized release. Shipped guard = patch 0040 (IN_ReconcileMouseButtons in
  IN_Commands + shell VKQ_iOS_MouseButtonsHeld): releases an engine-held K_MOUSEn no
  connected mouse is pressing; prints a console line when it fires; inactive with no
  hardware mouse. Not sim-reproducible; issue7 regression PASS; syntax checks OK.
  NOT yet on the OTA hub (hub = 1.2.1.6).
- Austin (mid-turn): if the fix is small/high-confidence and nothing else is open, go to
  public release. Prepared: build/notes-1.2.2.md (release notes), dp7 fast-forwards main
  (50+ commits), RELEASING.md read. Waiting for the explicit "go 1.2.2".

## Previous round (2026-11-04 afternoon) — 1.2.1.6 test build (branch `dp7`): #7 round 5 render scale
- Reporter on 1.2.1.5: first-click fix CONFIRMED. In-game pointer-lock paste:
  `prefersPointerLocked=1 pointerlock=unlocked` → scene eligible, iPadOS declines the lock
  on the external display. System policy; only the split-scene idea remains (3c).
- Monitor is really 4K UHD @ 120 Hz; iPadOS presents it as a 6016x3384 canvas at 120 Hz
  (`frames: screen max=120`). The 1.2.1.4 60 Hz pacing theory was WRONG (kept: correct
  binding). Real suspect: 20 Mpixel full-canvas passes/present/system downscale, which
  r_scale never touches.
- 1.2.1.6 (9fb89f4 + 85163ff): Display > "External Display Render Scale" (Native/75%/50%)
  lowers the Metal layer's contentsScale while external; patch 0039 makes the engine use
  bounds x contentsScale (= MoltenVK currentExtent) and rebuild the swapchain; vkq_mouse
  `drawable:` line. Sim: scripts/sim-verify-extscale.sh PASS (50% → 1024x1366 drawable on
  the 2048x2732 panel, full-screen; Native → full). vr-syntax-check OK.
- First 1.2.1.6 archive FAILED to link (_VKQ_iOS_DrawableSizeChanged): build-sim.sh does
  not rebuild build/ios/libvkquake.a — ran build-ios.sh, republished. Served IPA verified:
  1.2.1.6/49, setting + hook strings present, no remoteConsole. visionOS engine lib not
  rebuilt (shell stubs only; harmless). Copy: build/ota/vkQuake-1.2.1.6-iOS.ipa; replies:
  build/reply-7-1.2.1.6.md, build/reply-6-1.2.1.6.md. DECISIONS.md entry added.

## Previous round (2026-11-04 morning) — 1.2.1.5 test build (branch `dp7`): #7 round 4 + #6 menu flicker
- Reporter (robimart) on 1.2.1.3: **#8 confirmed working** on every server tried incl.
  hipnotic ("all seems to work well"). **#7 renders full-screen and upright on the
  monitor**; two leftovers: (a) still no pointer lock, (b) fps fell from a locked 120 to
  60-80 and does not improve at 320x200 / no MSAA.
- (b) diagnosed + fixed (b57d88f): the monitor is a 6K panel (6016x3384 ⇒ 60 Hz). The
  shell built its CADisplayLink with the class method, paced by the iPad's 120 Hz, while
  presents blocked on the 60 Hz monitor ⇒ pacing-bound 60-80. Now
  `[window.screen displayLinkWithTarget:]`, rebind on scene-screen change / screen mode
  change / connect / disconnect, and `vkq_mouse` prints a `frames:` line (bound screen
  max, preferred range, boundToWindowScreen). Sim: issue7 emulation PASS on the iPad
  Air 13" (M4) sim (D804DBF5), `boundToWindowScreen=1`, screenshots upright
  (artifacts/sim/2026-11-04-issue7r3-*; artifacts/ is gitignored).
- (a) pointer lock: the paste was from the console (relative=0, prefers=0) so it shows
  nothing about in-game. Reply asks for `bind f9 vkq_mouse` + in-game presses +
  condump; `unlocked` ⇒ iPadOS refuses on the external display (policy, next idea is
  the split-scene approach), `unavailable` ⇒ scene not eligible.
- #6 follow-up (reporter, 2026-11-04): first mouse click during the attract demo opened
  the menu and closed it again; click-hold-move kept it. Cause: the transparent
  attract-demo tap catcher's UITapGestureRecognizer also recognises indirect-pointer
  touches — the click opened the menu via SDL/GCMouse, then completed as a tap →
  Escape. Fix (2831ec5): allowedTouchTypes = direct + pencil. Not sim-testable (no
  mouse on the sim); sim issue7 run re-passed on the build.
- 1.2.1.4/47 then 1.2.1.5/48 OTA PUBLISHED (OTA_PUBLIC_GATE=1); 1.2.1.5 supersedes.
  Served IPA verified: 1.2.1.5/48, boundToWindowScreen present, no remoteConsole;
  copy at build/ota/vkQuake-1.2.1.5-iOS.ipa; reply drafts build/reply-7-1.2.1.5.md
  (carries the build + pointer-lock ask + #6 note) and build/reply-6-1.2.1.5.md.

## Previous round (2026-11-03 night) — 1.2.1.3 test build (branch `dp7`, RC line)
- `dp7` now carries, on top of 1.2.1.2: #7 round 3 (landscape-native predicate, SDL 0003
  + ios_touch.m; version line in `vkq_mouse`/`version`, patch 0037); DP7 Phase 0
  (0035, browser DP tag) and Phase A (0036, cl_dp7.c, + bounds fixes); #8 round 3
  (0038: plaque lowered on every content exit, 20 s signon watchdog, game-dir revert
  via `CL_ContentDownload_PreConnect` at the top of Host_Connect_f, early switch when
  the server's gamedir is installed, maps install into id1, abandoned plans cancelled,
  `fullserverinfo` executed, no LAN broadcast for explicit hosts). moddl harness
  94/94 PASS incl. live hipnotic switch + pieter switch-back; timedemo 969.
- 1.2.1.3 / build 46 OTA PUBLISHED (OTA_PUBLIC_GATE=1; first attempt refused: notes >
  420 chars — the hub kept serving 1.2.1.2, caught by the served-IPA check). Served IPA
  verified: 1.2.1.3/46, no remoteConsole, cl_dp7status/landscape-native/watchdog strings
  present, 7 mod entries. Copy for the issue: build/ota/vkQuake-1.2.1.3-iOS.ipa; reply:
  build/reply-8-1.2.1.3.md.
- Orchestrator lesson: `git commit -a` on STATUS.md swept an agent's files (e94e525);
  commit STATUS.md by path only while agents own the tree.

## Next steps
0. 1.3.0 device checks still open: 3D and VR in the headset, fps on the iPhone Air.
1. Perf on device: SSAO now defaults on for GPUs with subgroup ops, and fresh installs
   get vid_fsaa 4x. Measure timedemo on the iPhone Air; if it misses 60 fps, default
   r_ssao 0 / vid_fsaa 0 on iOS.
2. Device checks the sim can't do: real controller gyro/rumble, headset VR (rebuilt
   present path, depth copy), surface-loss recovery on backgrounding.
3. **#7 round 3 DONE on `dp7`** (fix files landed in e94e525 by accident of a `commit -a`
   on STATUS.md, plus 69d1cf1 = patch 0037 version line; nothing lost). Predicate =
   landscape-native panel OR not-main-screen OR hint, in SDL 0003
   (`UIKit_IsExternalDisplayScene`, + SetupWindowData no longer swaps w/h for external)
   and ios_touch.m `vkq_external_reason()`. `vkq_mouse` prints the app version first
   and `external=1 reason=landscape-native WxH`. Sim-proven for the hint and the
   un-hinted paths; the reporter's real case is the hardware test. Original finding: reporter's
   1.2.1.2 dump shows the external panel reported AS `UIScreen.mainScreen` with
   `screens=1` (the iPad's own panel is not listed while the game is on the monitor),
   so `UIKit_IsExternalDisplayScene()` / the shell hook (both keyed on
   "screen != mainScreen") never fire: supported=0x18, scene landscape-right, bounds
   1692x3008, drawable 3384x6016 ⇒ still rotated. New signal: the panel is
   LANDSCAPE-NATIVE (`nativeBounds` 6016x3384) while every iPad panel is
   portrait-native (2064x2752 etc.) ⇒ key both checks on
   `screen.nativeBounds.size.width > height` (plus the emulation hint). Expected after
   fix: orient=portrait, bounds 3008x1692, drawable 6016x3384, supported=0x2. Also
   reporter asks: print CFBundleShortVersionString/CFBundleVersion in `vkq_mouse`
   (iOS Settings shows no version). Then 1.2.1.3 test build (OTA_PUBLIC_GATE=1).
   Pointer lock on the external display is still not granted (Apple policy).
3'. **#8 round 3 (reporter condump on 1.2.1.2):** CTF download worked, `*` rows refuse
   cleanly. BUGS: (a) game dir sticks after moddl's `game hipnotic` → every later
   join "gamedir mismatch", a map was installed into hipnotic/maps; (b) stale
   "moddl: a download is already in progress" after an abandoned TF plan blocked
   AirQuake/Copper downloads; (c) hipnotic server 192.99.32.215:27501 stalled on the
   loading screen after the switch+rejoin (no error); (d) noise: `Unknown command
   "fullserverinfo"`, `UDP_Write, sendto: No route to host` bursts. Diagnosis DONE
   (scratchpad mp8c/REPORT.md + proposed.diff): (c) not reproduced on the oracle
   (direct -game hipnotic join completes; moddl is iOS-only) BUT the loading plaque is
   never lowered on the "Fetching…" Host_EndGame exits (cl_parse.c ~1264/~1312 and
   0026's) → blank screen up to 60 s hides the console; fix SCR_EndLoadingPlaque
   there + a 20 s signon watchdog; (a) only moddl issues `game`, nothing switches back;
   policy: `CL_ContentDownload_PreConnect` at the top of Host_Connect_f switches back
   when connecting elsewhere; maps install into id1 unless the server gamedir == ours;
   (b) moddl/mapdl state returns to idle only on reconnect or menu Cancel → PreConnect
   cancels both plans for a different target, Begin cancels an unattended prompt;
   (d) FTE sends `fullserverinfo "<info>"` without `//` → run via
   Cmd_ExecuteString(src_server) in the 0034 stufftext filter (not the cbuf: `;` in
   the info), fix the 8192-byte memcpy into a 1024 slot in cl_main.c:1348; (e) the
   "No route to host" bursts = NET_Connect's LAN broadcast search (255.255.255.255 +
   ff03::1) without Local Network permission; it also busy-waits ~1.5-2 s per
   connect → skip the LAN search for explicit IPs/DNS names. Fix round next on `dp7`. (#7 external display, #8 servers incl. TF and
   pieter). If #7 is still rotated, read the `vkq_mouse` paste (expect external scene
   orient=portrait, bounds 3008x1692, drawable 6016x3384, supported=0x2).
3a. DarkPlaces support — APPROVED by Austin. Plan: docs/DP7-PLAN.md on branch
   `dp7-plan` (d59edfc). Survey 2026-11-03: 26 DP servers listed, 13 answer, 0 players
   on any; 4 run protocol 15 and are joinable TODAY but our `*` rule stars them
   (DP never sends `nqprotocol`); 7 are DP7 Quake servers (no CSQC); 2 are Xonotic
   (CSQC, never joinable). Phase 0 DONE (a66b149, patch 0035 on the RC): DP rows tagged "DP ", stars only for needpass/Xonotic; 4 protocol-15 DP servers joinable; oracle joined 47.190.124.72:26001.
   Phase A DONE on `dp7` (35aa39c, b28f016; patch 0036, cl_dp7.c ~700 lines; gates: timedemo 969/985/1090 identical, 36 non-DP7 move packets byte-identical, moddl harness PASS, sim joined a local DP server + live Coopera/PART1CL3; Zeus needs mod content; Phase B = DP temp entities/effects/attachments/DP7 demos). Sonnet review: no non-DP7 regressions; bounds fixes DONE (e8c1b45, patch 0036; negative test with injected bad indices via a UDP relay passed). Were: (i) cl_dp7.c CLDP7_ParseSound — reject sound_num < 0 / msg_badread (MSG_ReadByte returns -1 past end → cl.sound_precache[-1]); (ii) cl_parse.c CL_ParseStatic via CL_ParseBaseline v7 (spawnstatic2): modelindex is a short → check < MAX_MODELS before cl.model_precache[]; CL_ParseStaticSound v2: sound_num short → check < MAX_SOUNDS (both upstream/666 paths too — guard without changing valid behaviour). Design was: new cl_dp7.c behind
   cl.protocol==PROTOCOL_DP7 — entity-delta reader, DP7 clientdata, opcodes 55/56/59,
   56-byte clc_move + frame acks; ~450 lines, 2 rounds; regression gate = identical
   timedemo counts + byte-identical move packet for non-DP7. A 230-line Python
   prototype in the plan's Appendix A already joined/walked/fired on 4 live DP7
   servers; a local DP dedicated server builds in 3 s for deterministic tests.
   Phase B (effects, DP7 demos) later; Phase C (CSQC) no-go.
3c. Later candidates: NetQuake.io in-protocol download (`cl_serverextension_download`);
   #7 split-scene idea (input scene on iPad + render scene on external display, how
   Jump Desktop does it) if pointer lock on external displays matters; 0026's
   missing-map exit still lacks SCR_EndLoadingPlaque (60 s freeze, untested).
3b. Release: when Austin OKs, set both plists to 1.2.2 (build 46) on `issue-7-external-display`,
   merge, release (RELEASING.md loop), ask robimart for `vkq_mouse` output and the
   external-display result. If the orientation hook does not fix #7, next candidates:
   log the scene's interfaceOrientation/screen on `windowScene:didUpdateEffectiveGeometry:`
   and SDL's UIKit_ComputeViewFrame on the external screen.
4. Investigate the iPad-sim square frame (see Last round): compare vid.width/height
   and the CAMetalLayer drawableSize on the iPad Air 13" sim vs the iPhone Air. Issue #4/#5 replies; `~` in menu text fields; add a shutdown trap to
   `scripts/sim-verify.sh`; drop SDL patch 0003 when upstream SDL moves off
   statusBarOrientation; consider a different bridge port than quake3e's 27999.

## Open questions
- Austin: paste build/reply-7-1.2.2.md on #7, build/reply-6-1.2.2.md on #6 and close it,
  build/reply-8-1.2.2.md on #8 and close it (gh posting was denied to the session).
  Default if not done: issues stay open with the release live.
- #6 test build 1.2.3.2: Austin uploads build/ota/vkQuake-1.2.3.2-iOS.ipa and posts
  build/reply-6-1.2.3.2.md on #6 (fill `<link>`). Default if not done: hub only.
- #6: merge `issue6-mouse-buttons` / release 1.2.4 only after the reporter confirms
  (Austin's call). Default: branch stays unmerged. Next dump: read the `gN "name"` lines
  first — they say whether the flaky stream is a Razer duplicate or the trackpad.
- Pointer lock on an external display: iPadOS declines; only the split-scene idea (input
  window on the iPad panel) remains. Default: not pursued unless the reporter pushes.
- #8 is confirmed fixed by the reporter on 1.2.1.3; close it at the 1.2.2 release.
- (1.2.2 released — the release question is closed.)
- DP7 Phase B (DP-only temp entities/effects, attachments, DP7 demos): default later.
- VR docs on `vr-notes-private`: default keep local, never push.

## Live claims
None. No agents running; iPhone Air sim (lane 2) shut down. Branch `issue6-mouse-buttons`
checked out (committed; untracked .claude/, docs/IOS-AUDIO-SESSION-GUIDE.md pre-existing).
vendor/SDL carries patch 0004 applied in place. `main` = `origin/main` = v1.2.3.
