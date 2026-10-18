# Bevy 0.19 notes (verified against bevy 0.19.1 sources used by this project)

Official: release post https://bevy.org/news/bevy-0-19/ — migration guide https://bevy.org/learn/migration-guides/0-18-to-0-19 (TODO: distill the full guide).

## Used here and confirmed to compile
- Buffered events are **Messages**: `#[derive(Message)]`, `app.add_message::<T>()`, `MessageWriter::write`, `MessageReader::read`, `Messages<T>::drain()` in tests.
- Custom schedule: `#[derive(ScheduleLabel)]`, `app.init_schedule(L)`, `world.run_schedule(L)`.
- Fixed step: `Time::<Fixed>::from_hz(..)`, `Time<Fixed>::overstep_fraction()` for interpolation.
- Input: `bevy::input::InputSystems` (system set), `ButtonInput<KeyCode/MouseButton>`, `Gamepad` is a component (`left_stick()`, `right_stick()`, `pressed(GamepadButton::South)`); `LeftTrigger` = bumper, `LeftTrigger2` = analog trigger. `AccumulatedMouseMotion`, `AccumulatedMouseScroll` resources.
- Window cursor: `CursorOptions` is a **component** on the window entity (`grab_mode: CursorGrabMode`, `visible`).
- Lights: `shadow_maps_enabled` (not `shadows_enabled`) on `DirectionalLight`/`PointLight`; also `contact_shadows_enabled`. Ambient: `GlobalAmbientLight` resource (per-camera `AmbientLight` is a component). `CascadeShadowConfigBuilder`, `NotShadowCaster` live in `bevy::light`.
- Fog: `bevy::pbr::DistanceFog` + `FogFalloff` on the camera.
- Text: `TextFont::from_font_size(..)`; `font_size` is a `FontSize` enum (`Px`, `Vw`, `Rem`, ...). Text backend is parley.
- UI: `Node` with `px(..)`/`percent(..)` helpers, `BorderColor::all(..)`, `TextLayout::justify(Justify::Right)`.
- `bevy` with `default-features = false, features = ["std"]` gives app/ecs/math/time/transform for the headless sim crate.

## Headline 0.19 changes to know about
- BSN scenes (`bsn!`), render graph replaced by systems, `FontSize` enum, contact shadows, rect area lights, infinite grid + transform gizmo, resources-as-components.
