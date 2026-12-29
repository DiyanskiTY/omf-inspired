# Old Bevy client

The first 3D version of the game. It gets no new work; the current game is in [`godot/`](../../godot/README.md). It stays because it still has practice tools that Godot does not: hitbox view, dummy recording, combo trials, gamepad.

Start it with `cargo run` in the project folder (the first build takes long). `OMF_WINDOWED=1` starts it in a window, `OMF_FIGHTERS=vex,striker` picks the fighters.

F1 hitboxes, F2 dummy behaviour, F3 reset, F4 refill, F5 record and F6 replay the dummy, F7 combo trials, F8 / F9 change your / the dummy's fighter, F11 fullscreen, H help. Gamepad: left stick move, right stick aim, X light, Y heavy, LB guard, B dodge, A jump, D-pad skills.

Its models and clips are described in [asset-contract.md](../../docs/asset-contract.md). They are placeholders and no reference for the new look.
