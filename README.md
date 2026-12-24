# Godot-Groundwork

**English** · [日本語](https://github.com/Geo-Jagaimo/godot-groundwork/blob/main/README.ja.md) · Godot 4.4+ · GDScript · [MIT](LICENSE)

**Select a place on a map in Godot and turn it into a 3D scene.** Groundwork builds terrain meshes and collision shapes from elevation tiles. Add aerial imagery and OpenStreetMap (OSM) buildings, roads and water, then instance the scene in your game or export it to glTF.

| Mt. Fuji summit · 3 km × 3 km | Shibuya Station · Buildings and roads |
| --- | --- |
| ![Mt. Fuji's crater and slopes textured with aerial imagery](https://raw.githubusercontent.com/Geo-Jagaimo/godot-groundwork/main/docs/preview.png) | ![Building and road meshes over aerial imagery of Shibuya Station](https://raw.githubusercontent.com/Geo-Jagaimo/godot-groundwork/main/docs/preview_osm.png) |

<sub>Both previews use processed [GSI Tiles](https://maps.gsi.go.jp/development/ichiran.html) from the Geospatial Information Authority of Japan. Elevation comes from DEM10B for Mt. Fuji and DEM5A for Shibuya. Both use seamless aerial photos. Shibuya buildings and roads [© OpenStreetMap contributors (ODbL)](https://www.openstreetmap.org/copyright).</sub>

[First import](#first-import) · [Terrain and city layers](#terrain-and-city-layers) · [Re-importing](#re-importing) · [Scripting](#scripting) · [Distribution and credits](#distribution-and-credits) · [Network settings](#network-and-settings) · [Troubleshooting](#troubleshooting) · [Development](#development)

## First import

### Install the add-on

- **In an existing project**, [download the latest godot-groundwork.zip](https://github.com/Geo-Jagaimo/godot-groundwork/releases/latest/download/godot-groundwork.zip), extract it and copy `addons/groundwork/` into your project. Check that `res://addons/groundwork/plugin.cfg` exists. If packaging is still running, the [development ZIP](https://github.com/Geo-Jagaimo/godot-groundwork/archive/refs/heads/main.zip) is also available.
- **To walk around in the demo**, run `git clone https://github.com/Geo-Jagaimo/godot-groundwork.git` and open the repository's `project.godot`. The distribution ZIP omits the demo, tests and development tools.

Enable **Godot-Groundwork** under **Project → Project Settings → Plugins**. The **Geo** dock appears on the right. Groundwork uses standard Godot nodes and runs without GDAL or other add-ons. The built-in services need an internet connection to fetch uncached maps and terrain.

> **Try the demo before importing.** In a clone, open `demo/runtime.tscn` and press F6. It downloads elevation around Mt. Fuji and places a player on the terrain. The terrain stays in memory for this run.

### Import Mt. Fuji

1. Enter `35.3606, 138.7274` in the **Geo** search field and press Enter. Drag to pan and use the wheel to zoom.
2. **Shift+drag** around the summit. Use the dimensions in the dock to aim for a square about 1.5 km across. Drag inside the selection to move it, drag an edge or corner to resize it, or Shift+click to clear it.
3. Set **Name** to `demo` and **Output** to `res://geo/`. Choose **GSI DEM10B** for **Elevation**, **10 m** for **Resolution**, **GSI Aerial Photo** for **Imagery**, and **+1** for **Imagery zoom**. Leave **Collision** on and the three OSM layers off.
4. Check the tile count and estimated memory, then press **Import**. You can cancel until saving starts. Choose **Open Scene** to inspect `res://geo/demo/demo.tscn`, or open another scene and choose **Add to Current Scene**.

**Run the demo.** Press F5 in the cloned project. `demo/main.tscn` loads the imported scene and places a player 2 m above the ground at its centre. Move with WASD, look with the mouse, hold Shift to run, press Space to jump, F to toggle flight and Esc to release the mouse.

The demo supplies the player, camera and lighting. In your own game, keep these in a parent scene and instance the terrain as a child so you can regenerate it independently.

## Terrain and city layers

### Choose your data

| Dock control | Built-in provider IDs | Coverage and purpose |
| --- | --- | --- |
| Elevation | `terrarium_aws` | Terrain Tiles, the default. Global, up to z15 |
| Elevation | `mapterhorn` | Global, 512 px tiles up to z16. Source resolution varies by region |
| Elevation | `gsi_dem10b` / `gsi_dem5a` / `gsi_dem1a` | Japan, 10 m / 5 m / 1 m DEMs up to z14 / z15 / z17. Partial coverage for 5A and 1A |
| Imagery | `gsi_seamlessphoto` | Aerial photos of Japan at z14–18. Choose **None** to colour the terrain by elevation |
| Overpass | `overpass_main` / `overpass_private_coffee` | Fetch selected OSM layers. Backup server off by default |
| Map beside the search field | `osm_standard` / `gsi_pale` | Editor backgrounds only. These tiles stay out of the generated scene |

**Try a city block.** Enter `35.6595, 139.7005` and select a square about 500 m across near Shibuya Station. Change the name to `shibuya` and enable the layers you want.

- Enable **Buildings** to extrude footprints into flat-roofed buildings. Height comes from `height`, then `building:levels` × 3 m, then **Default height** (6 m initially). Enabling **Collision** adds building collision shapes, too.
- The **Roads** layer creates ribbons grouped by road class. Bridges follow the terrain, crossings overlap, and tunnels and underground ways are skipped. The terrain provides the walking surface. Set `GwImportRequest.road_widths` to override widths in metres by `highway` tag.
- The **Water** layer creates surfaces for lakes and ponds and ribbons for linear features such as rivers and canals. Water has no collision.

### Control the cost

The selection sets the centre of the scene and the bounds of the OSM query. **Terrain extends to the edges of the elevation tiles** covering the selection, so you may see land outside the rectangle.

With **Collision** enabled, terrain uses `HeightMapShape3D` and buildings use `ConcavePolygonShape3D`. Terrain collision follows the mesh detail you choose, even when distant chunks switch to coarser meshes.

| Goal | Setting |
| --- | --- |
| Fetch fewer elevation tiles | Increase **Resolution** in metres. Groundwork picks the zoom closest to that sample spacing |
| Reduce image downloads and texture memory | Lower **Imagery zoom** (default +2) or choose **None**. GSI aerial photos have a minimum zoom of 14 |
| Reduce terrain triangles | Change **Mesh detail** from **Full** to **1/2** or **1/4**. Sampling happens after download, so the source tile count stays the same |
| Draw less detail in the distance | **Distance LOD** adds 0–3 coarser meshes per chunk (default 2). Each level saves rendering work at a distance but adds to the import size |
| Reduce the number of chunks | Choose 64, 128 (default) or 256 cells for **Chunk size**. Larger chunks mean fewer meshes and larger individual textures |

<details>
<summary>Import limits and warnings</summary>

- Each side of the selection can span up to 50 km. The raw elevation grid is limited to 16,384 samples per side before decimation. Warnings start above 20 km, above 60° absolute centre latitude or above 10 million terrain triangles.
- The terrain budget defaults to 2,048 MiB (`GwImportRequest.terrain_budget_mib`). The estimate includes elevation, meshes, LODs, collision and imagery. It excludes OSM. Actual peak memory varies.
- The plan warns above 2,000 remote tiles and stops above 5,000. During import, elevation, fallback parents and imagery share a limit of 5,000 new remote tile jobs. Cache hits and retries do not count.
- OSM queries are limited to 25 km² per selection. Water generation has a separate budget of 1.5 million vertices. If it exceeds that budget, the import skips water and reports a warning.

</details>

## Re-importing

Groundwork writes to `<Output>/<Name>/`, or `res://geo/demo/` in the example. **Keep the folder together, including hidden files.**

| File or folder | Contents |
| --- | --- |
| `demo.tscn` | A `GwSceneRoot` (`Node3D`) containing `Terrain` and, when available, `Buildings`, `Roads` and `Water` |
| `heightfield.res` / `georef.tres` | Grid heights, geographic reference and credits |
| `terrain/` | Chunk meshes, LODs, collision and textures. The editor normally imports PNGs with mipmaps. Headless builds outside the editor save `.res` textures |
| `buildings/` / `roads/` / `water/` | Meshes and materials for generated layers, plus optional building collision |
| `import_request.tres` | Reusable `GwImportRequest`. Overwrite permission resets on save |
| `.groundwork-files.json` | Paths and hashes used to decide which generated files can be replaced or removed |
| `ATTRIBUTION.md` | Selected bounds, data credits and links to provider terms |

The demo repository ignores `/geo/` in Git. If you plan to share generated assets, check your project’s ignore rules.

Use the same **Output** and **Name**, press **Import** and confirm the overwrite. In a script, load the saved request and set `req.overwrite = true` for that run.

- **Keep your edits.** Groundwork reuses the `*_material.tres` files for buildings, roads and water. Put extra objects and game logic in the parent scene.
- **Resolve a conflict.** If a target file was edited or lacks a matching record, as can happen with older imports, Groundwork stops before writing. Import under a new name and transfer your changes. Only after a successful scene save does Groundwork remove obsolete, unchanged generated files.
- **Recover from a save error.** Leave room for temporary copies of files being replaced. On a reported failure, Groundwork attempts to restore them. If recovery fails, the warning identifies the retained backup. There is no automatic recovery after a crash or power loss.

## Scripting

### Place a marker at ground level

The local XZ origin is at the centre of the selection. Groundwork scales Web Mercator by the cosine of the centre latitude to approximate metres. **+X points east, −Z points north and +Y is elevation in metres.** Get the ground height at the centre with `world.sample_elevation(Vector2.ZERO)`.

```gdscript
func place_marker(world: GwSceneRoot, marker: Node3D) -> void:
	marker.global_position = world.geo_to_global(35.3606, 138.7274)
	var lat_lon := world.global_to_geo(marker.global_position)
	print(lat_lon[0], ", ", lat_lon[1])
```

Pass the Mt. Fuji `GwSceneRoot` and a marker already in the scene tree. Omitting the elevation in `geo_to_global()` samples the terrain. Use `geo_to_local()` and `local_to_geo()` for coordinates relative to the imported root. Height samples outside the grid clamp to its edge.

### Save a scene from a script

This example selects a 1,500 m square centred on Mt. Fuji. `GwImportPlan` validates the request before download. `GwWorldBuilder.build()` writes `res://geo/demo/demo.tscn`. Change `import_name` if `demo` already exists.

```gdscript
extends SceneTree


func _initialize() -> void:
	import_fuji.call_deferred()


func import_fuji() -> void:
	var req := GwTerrainLoader.request_around(
		35.3606, 138.7274, 1500.0, "gsi_dem10b", "gsi_seamlessphoto"
	)
	req.import_name = "demo"
	req.imagery_zoom_offset = 1
	var plan := GwImportPlan.from_request(req)
	if not plan.is_valid():
		printerr("\n".join(plan.errors))
		quit(1)
		return
	print(plan.describe())

	var result := await GwWorldBuilder.new().build(req)
	for warning in result.warnings:
		print(warning)
	if result.ok:
		print(result.scene_path)
	else:
		printerr(result.error_message)
	quit(0 if result.ok else 1)
```

Save the script as `res://import_fuji.gd` and run these commands from the project root.

```bash
godot --headless --path . --import
godot --headless --path . --script res://import_fuji.gd
```

With the bundled presets and default mesh settings, expect 2 elevation tiles, 8 imagery tiles, 8 chunks and an estimated 35 MiB of terrain memory. To specify the southwest and northeast corners, set `req.bbox = GwGeoBBox.from_sw_ne(south, west, north, east)`.

### Build terrain at runtime

Attach this script to a `Node3D`. `GwTerrainLoader` adds the terrain as a child scene. It writes the tile cache and log under `user://` without saving a scene file. See `demo/runtime.tscn` for an example with a player and camera.

```gdscript
extends Node3D


func _ready() -> void:
	var loader := GwTerrainLoader.new()
	loader.request = GwTerrainLoader.request_around(35.3606, 138.7274, 1500.0, "gsi_dem10b")
	add_child(loader)
	var result := await loader.build()
	if not result.ok:
		push_error(result.error_message)
		return
	print(loader.scene_root.sample_elevation(Vector2.ZERO))
```

To manage the nodes yourself, create a `GwWorldBuilder` and a `GwImportResult`, then call `await builder.build_nodes(req, result)`. Add the returned `GwSceneRoot` to the tree on success. On failure the method returns `null` and sets `result.error_message`.

## Distribution and credits

For a game with fixed locations, import them in the editor and ship the scenes with their referenced resources. Keep `addons/groundwork/` in the project. Runtime downloads connect each player's device directly to the selected providers.

**Export to another 3D tool.** After import, choose **Export glTF…** and save a `.glb` or `.gltf` file. In scripts, `GwGltfExporter.export_scene(world, "user://demo.glb")` returns an `Error`. The export includes full-detail terrain, buildings, roads, water, materials and textures. It omits collision, coarser LODs and the credits overlay.

**Credit the data.** The add-on code uses the [MIT licence](LICENSE). Geographic data has separate terms. Review `ATTRIBUTION.md` and keep the default **Map credits** button accessible, or display `world.get_attribution()` in your game's menu or credits. Include the credits wherever you use an exported model.

- **Elevation and imagery.** Check the sources for the area you actually use in the [Terrain Tiles credits](https://github.com/tilezen/joerd/blob/master/docs/attribution.md), [Mapterhorn attribution list](https://mapterhorn.com/attribution) or [GSI tile catalogue](https://maps.gsi.go.jp/development/ichiran.html). Include © Axelspace for areas with GRUS imagery.
- **OSM.** A suitable credit is [© OpenStreetMap contributors · Open Database License (ODbL)](https://www.openstreetmap.org/copyright). Check the [game attribution guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines#Computer_games_and_simulations) and [Produced Work guidance](https://osmfoundation.org/wiki/Licence/Community_Guidelines/Produced_Work_-_Guideline). Redistributing raw JSON or extractable data, or publicly using a derivative database or works based on it, can involve share-alike and machine-readable data or change-set obligations. See [ODbL sections 4.2–4.6](https://opendatacommons.org/licenses/odbl/1-0/).

## Network and settings

**Place search.** The dock parses `lat, lon` and `z/x/y` locally. Moving the map can still fetch background tiles. Place-name search starts disabled. To opt in, open **Editor Settings**, set `groundwork/geocoder/endpoint` to a Nominatim-compatible HTTPS search URL including the path and no query string, then enable `groundwork/geocoder/enabled`. HTTP also works on `localhost` and `127.0.0.1`. Pressing Enter sends place names to the displayed service. Avoid personal or confidential information.

The [public Nominatim policy](https://operations.osmfoundation.org/policies/nominatim/) limits the entire application to one request per second across all users. Local throttling and caching cannot enforce this across devices. Use a shared proxy with rate limiting and caching or another service when needed.

**OSM downloads.** Groundwork combines the selected bounds and layers in one query. On a cache miss it sends the query to the **Overpass** endpoint. A rate-limited request may be retried. It tries a backup only if you select one under **On failure**. In scripts, set both `osm_fallback_provider` and `osm_use_fallbacks = true`. Avoid relying on [overpass-api.de](https://dev.overpass-api.de/overpass-doc/en/preface/commons.html) as a distributed game's backend. Consider a self-hosted or contracted service for live data. [Private.coffee](https://overpass.private.coffee/) restricts military and critical infrastructure uses, among others.

<details>
<summary>Custom providers, API keys, caching and defaults</summary>

- Save a `GwTileProvider` resource in `res://groundwork_providers/` and press **Reload Providers**. Set `id`, `kind`, `url_template`, zoom range, credits and terms URL. Reusing an ID overrides the bundled preset. A tile URL looks like `https://example.org/{z}/{x}/{y}.png`. Elevation sources need a Terrarium or GSI DEM decoder. [OSM standard tiles](https://operations.osmfoundation.org/policies/tiles/) are for the editor background only.
- For tiles requiring an API key, enable `requires_api_key` and put `{key}` in the template. Set the value in **Editor Settings** under `groundwork/api_keys/<id>` or supply `builder.api_keys` in scripts. Keep secrets out of provider files.
- **Editor Settings** → `groundwork/network/concurrency` controls simultaneous tile downloads during import (default 6). **Project Settings** → `groundwork/defaults/` contains `elevation_provider`, `imagery_provider`, `target_resolution_m` and `output_dir`. Use `groundwork/log_level` for console verbosity.
- **Clear Cache** clears `user://groundwork_cache/`. Bundled Overpass endpoints cache responses for seven days, keyed by endpoint, `data_version` and query. Local files and non-cacheable endpoints bypass this cache.
- `GwTerrainLoader` builds a User-Agent from the project name and version. Set `loader.user_agent` to include contact details.

</details>

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| **Import** is disabled | Read the red errors in the dock. Choose a folder under `res://` without parent references or symbolic links |
| Elevation is missing | Groundwork tries up to four lower zoom levels for missing tiles. It interpolates gaps and fills distant gaps with a minimum elevation. Switch sources if the selection has no valid elevation |
| Photos or OSM layers are missing | Terrain uses elevation colours if all imagery is missing. A failed Overpass query skips the OSM layers. Check warnings even when the import succeeds |
| F5 cannot find the terrain | The demo expects `res://geo/demo/demo.tscn`. For a different import, change `terrain_scene` on the root of `demo/main.tscn` |

The last import log is at `user://groundwork_last_import.log`. Before reporting a bug, redact locations and queries from logs, screenshots, `import_request.tres` and `ATTRIBUTION.md`. Keep API keys and cached responses private.

## Development

<details>
<summary>Tests, code style and manual releases</summary>

Run these commands from the root of a clone with `godot` on your PATH. CI uses Godot 4.4.1 and [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) 4.5.0. Install the latter with `python3 -m pip install gdtoolkit==4.5.0` in a virtual environment. The gdUnit4 installer replaces the development copy of `addons/gdUnit4/`. After setup, unit tests run offline.

```bash
./tools/install_gdunit4.sh
godot --headless --path . --import
godot --headless --path . -s res://tools/check_scripts.gd
godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
  --ignoreHeadlessMode -c -a res://addons/groundwork/tests/unit
gdlint addons/groundwork demo tools
gdformat --check addons/groundwork demo tools
python3 -B -m unittest discover -s tools -p 'test_*.py'  # Python 3.12
```

The editor integration test uses the network and imports Mt. Fuji into `res://geo/selftest/`. Reserve that name for the test.

```bash
godot --headless --editor --path . -- --groundwork-selftest
```

Run `git config core.hooksPath tools/hooks` to enable pre-commit checks. Use [Conventional Commits](https://www.conventionalcommits.org/).

Publish a stable GitHub release manually with a tag like `1.0.5` or `v1.0.5`. Use **Generate release notes** or write your own. **Sync published release** builds `godot-groundwork.zip` from that tag, stamps the version in `plugin.cfg` and the default User-Agent, and attaches the ZIP to the release. GitHub's source archives keep the original tagged files.

Merge the workflow's PR to sync both fields and `CHANGELOG.md` on `main`. If the release description is empty, the workflow generates notes for the changelog. To retry or package an older release, go to **Actions → Sync published release → Run workflow**, select `main` and enter the exact tag (e.g. `1.0.4`). The workflow never replaces an existing asset. Releases must allow new attachments, and GitHub Actions must be allowed to create pull requests.

</details>
