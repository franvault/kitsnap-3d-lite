# KitSnap 3D — Quickstart Guide

## 1. Enable the Plugin
1. Copy `addons/kitsnap_3d/` into your project's `addons/` folder.
2. Go to **Project → Project Settings → Plugins** and enable **KitSnap 3D**.
3. The **KitSnap 3D** dock appears on the right sidebar (`Zoo`, `Snap`, plus `Spline` and `Foliage` in Pro).

## 2. Asset Zoo & Placement Shortcuts
- Click **Scan** in the **Zoo** tab to index `.tscn`, `.scn`, `.glb`, `.gltf`, and `.obj` files.
- Select a modular piece and **Left-Click** inside the 3D viewport to place it.
- **`R`**: Rotate placement yaw by `+90°`.
- **`Shift + R`**: Rotate placement yaw by `+45°`.
- **`Tab`** *(Pro)*: Cycle through nearby compatible magnetic sockets.
- **`Ctrl + Z` / `Ctrl + Y`**: Atomic Undo/Redo (entire brush strokes and spline rebuilds revert in one step).

## 3. Magnetic Socket Naming Convention (Pro)
Add native `Marker3D` children to your modular `.tscn` scenes:
- `KS_Socket` or `KS_Socket_01` → type **`"any"`** (matches any socket).
- `KS_Socket_Wall_L`, `KS_Socket_Wall_R` → type **`"wall"`** (matches `"wall"` or `"any"`).
- `KS_Socket_Floor_N` → type **`"floor"`**.
- `KS_Socket_Fence_L` → type **`"fence"`**.
- `KS_Socket_Top`, `KS_Socket_Prop` → custom tags work automatically!
- Orient the `Marker3D` so its forward (`-Z` / `+Z`) points outward from the connection face. KitSnap rotates opposing faces by `180°` so pieces meet flush.

## 4. `Path3D` Spline Placement (Pro)
1. Create a standard Godot `Path3D` node and draw a `Curve3D`.
2. Select your piece in **Zoo**, select the `Path3D`, open the **Spline** tab, choose **Spacing** or **Count**, and click **Rebuild Selected Path3D**.
3. Click **Bake Native** to strip `kitsnap_spline_cfg` metadata, leaving pure independent nodes.

## 5. Chunked `MultiMeshInstance3D` Foliage Brush (Pro)
1. Select a prop/bush/tree in **Zoo**.
2. Open the **Foliage** tab, configure **Radius**, **Density**, **Max Slope°**, **Min Space**, and **Chunk Size** (`8m`, `16m`, or `32m`).
3. Enable **Brush Active** and drag on your 3D terrain.
4. Each XZ cell stores its own `MultiMeshInstance3D` named `Chunk_<x>_<z>` with exact **`custom_aabb`** recalculated after every stroke for true frustum culling.
5. Toggle **Erase Mode** to remove instances; empty chunks are automatically deleted.

## 6. Recommended Modular Packs (FranVault)
- **GridCraft 3D Vol. 1:** https://franvault.itch.io/gridcraft-3d
- **GridCraft 3D Vol. 2:** https://franvault.itch.io/gridcraft-3d-vol2
- **Series 2 Bundle:** https://itch.io/s/252127/franvault-series-2-engine-ready-collection
