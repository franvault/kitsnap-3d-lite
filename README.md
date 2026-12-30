# KitSnap 3D Lite (MIT) — v1.0.0

**Free, Open-Source Pure GDScript Level Placement Tool for Godot 4.3–4.8 (0% AI · Zero Nagware · Zero Lock-In)**

KitSnap 3D Lite gives you a fast, lightweight modular placement workflow inside the Godot 4 editor with zero external dependencies and zero runtime scripts attached to placed nodes.

## What's Included (MIT License)
- **Asset Zoo Scanner:** Browse `.tscn`, `.scn`, `.glb`, `.gltf`, and `.obj` pieces from a library folder with search filtering.
- **Async Thumbnail Queue:** Regulated thumbnail previewing with LRU caching.
- **Metric Grid Snap (`0.25–4.0 m`) & Surface Normal Alignment:** Gimbal-lock-safe placement with `R` (`90°`) and `Shift+R` (`45°`) rotation.
- **Vertex Snap:** Lock placed modules to nearby mesh vertices.
- **Atomic UndoRedo:** Preserves native `.tscn` instances with zero lock-in scripts.
- **Godot 4.3–4.8 Dock Compatibility:** Adapts cleanly between `add_control_to_dock` (4.3–4.5) and `EditorDock` (4.6–4.8).

## Installation
1. Copy `addons/kitsnap_3d/` into your Godot 4 project's `addons/` directory.
2. Enable **KitSnap 3D** in `Project -> Project Settings -> Plugins`.
3. Open the **KitSnap 3D** dock and run `Scan` to index your modular kit.

## Zero Lock-In Guarantee
Every node placed with KitSnap 3D Lite is a native Godot `PackedScene` instance. Remove `addons/kitsnap_3d/` at any time and your project continues to export and run identically.

## License
MIT License — see `LICENSE`.

## Support & Pro Edition
- Support & updates: https://franvault.dev
- **KitSnap 3D Pro** ($24.99 USD): https://franvault.itch.io/kitsnap-3d — adds **Magnetic `Marker3D` Sockets**, **live `Path3D` Splines** (with Bake Native), and **Chunked `MultiMeshInstance3D` Foliage Brush** (`custom_aabb` + auto-culled empty chunks).
- Compatible modular kits: [GridCraft 3D Vol. 1](https://franvault.itch.io/gridcraft-3d) · [GridCraft 3D Vol. 2](https://franvault.itch.io/gridcraft-3d-vol2) · [Series 2 Collection](https://itch.io/s/252127/franvault-series-2-engine-ready-collection).
