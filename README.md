# Godot-Groundwork

Pick an area on a map inside the Godot editor and get a **walkable scene of the real
world** — terrain mesh with distance LOD, collision, aerial imagery and OpenStreetMap
buildings, roads and water — built only from standard Godot nodes. Export it to glTF, or
load places while your game runs. Pure GDScript: no GDExtension, no GDAL, no other addons.

![Mt. Fuji summit imported with Godot-Groundwork](docs/preview.png)

<sub>Mt. Fuji summit, 3 km × 3 km. 出典：国土地理院「地理院タイル（標高タイル DEM10B、全国最新写真（シームレス））」を加工して作成</sub>

![Shibuya with OpenStreetMap buildings and roads](docs/preview_osm.png)

<sub>Shibuya station area. Buildings and roads [© OpenStreetMap contributors (ODbL)](https://www.openstreetmap.org/copyright). 出典：国土地理院「地理院タイル（標高タイル DEM5A、全国最新写真（シームレス））」を加工して作成</sub>

## Quick start

1. Copy `addons/groundwork/` into your project and enable **Godot-Groundwork** in
   *Project → Project Settings → Plugins*. A **Geo** dock appears on the right.
2. Enter `lat, lon` or `z/x/y` (place search is opt-in), then **Shift+drag** on the map to select an
   area. Choose an elevation provider (and imagery, if available for the area), and tick
   **Buildings** / **Roads** / **Water** for OpenStreetMap data.
3. Press **Import**, then **Open Scene** — or **Add to Current Scene** and drop a
   character on it.

Requires **Godot 4.4 or later**.

Re-imports temporarily back up the files they replace. Allow enough free space for
those copies. On a reported save error the importer restores the previous files and
removes new ones. If restoration fails, the warning identifies the retained backup.
Automatic recovery after a crash or power loss is not supported.

## What you get

```
res://geo/<name>/
├── <name>.tscn            GwSceneRoot (Node3D)
│                            ├── Terrain → Chunk_XXX_YYY (MeshInstance3D)
│                            │             ├── Lod1, Lod2 (coarser MeshInstance3D, by distance)
│                            │             └── StaticBody3D → CollisionShape3D (HeightMapShape3D)
│                            ├── Buildings → Chunk_XXX_YYY (MeshInstance3D) → … (ConcavePolygonShape3D)
│                            ├── Water (MeshInstance3D)
│                            └── Roads → Residential, Primary, … (MeshInstance3D per road class)
├── georef.tres            GwGeoReference: origin, scale, attribution
├── heightfield.res        GwHeightfield: the full elevation grid
├── import_request.tres    settings for re-import (overwrite permission resets)
├── .groundwork-files.json generated file paths and hashes
├── ATTRIBUTION.md         who to credit
├── terrain/               chunk_XXX_YYY.mesh / _lod1.mesh / .png / _collision.res
├── buildings/             chunk_XXX_YYY.mesh / _collision.res, building_material.tres
├── roads/                 <class>.mesh, <class>_material.tres
└── water/                 water.mesh, water_material.tres
```

- Chunks (128 cells by default) share their border vertices, so there are no seams.
- **Distance LOD**: each chunk also gets coarser meshes (half and quarter detail by
  default) shown by `visibility_range`; skirts along chunk borders hide the cracks
  between levels. Collision always uses full detail.
- Mesh and collision come from the same heights and match exactly.
- PNG textures go through the editor's import pipeline (VRAM compressed, mipmaps).
- A small attribution label (`CanvasLayer`) is added to the scene; keep it, or credit
  the data elsewhere (see below).

### Re-importing safely

An overwrite updates unchanged generated files and removes obsolete ones only after
the scene saves successfully. Edited materials are reused. Keep `.groundwork-files.json`
with the output folder so the importer can verify which files it owns.

If a destination is edited or untracked, the import stops before writing. This includes
outputs from older versions without a manifest. Import under a new name and transfer
any edits you want to keep.

## Coordinates

Web Mercator around the centre of the area, scaled to approximate metres:
**+X = east, +Y = up (metres), −Z = north**. Scale error is about 0.05 % at ±5 km
(35°N), so it is fine for games; the dock warns above 20 km or 60° latitude.

```gdscript
var world := $Shibuya as GwSceneRoot
var pos := world.geo_to_local(35.6595, 139.7005)   # y = terrain height
var lat_lon := world.local_to_geo($Player.position)  # PackedFloat64Array [lat, lon]
var h := world.sample_elevation(Vector2(pos.x, pos.z))
```

## OpenStreetMap buildings, roads and water

Buildings, roads and water come from one [Overpass API](https://wiki.openstreetmap.org/wiki/Overpass_API)
query per import (areas up to 25 km²), cached for 7 days in `user://groundwork_cache/overpass/`.

- **Buildings** are extruded with flat roofs. Height comes from `height`, else
  `building:levels` × 3 m, else 6 m (both adjustable). Walls start 0.5 m below the lowest
  ground point so they never float on slopes. Courtyards (inner rings of multipolygons)
  are cut out, with walls facing into them. Buildings are merged per terrain chunk and
  get `ConcavePolygonShape3D` collision.
- **Roads** are ribbons draped over the terrain, with widths per `highway=*` type
  (`GwImportRequest.road_widths` overrides them) and one mesh and material per class.
  They have no collision of their own; you walk on the terrain beneath.
- **Water**: lakes, ponds, reservoirs and river areas (with islands cut out) are draped
  just above the terrain, which already sits at the water level in most elevation data;
  rivers, streams and canals are drawn as ribbons. No collision.
- Materials are saved as `building_material.tres`, `<class>_material.tres` and
  `water_material.tres`; edit them freely — a re-import keeps your edited materials.
- Current limits: flat roofs only; tunnels and underground ways are skipped; bridges
  follow the terrain; crossings simply overlap.

Only the selected endpoint receives the area unless you choose a backup in **On failure**
(in scripts set both `osm_fallback_provider` and `osm_use_fallbacks = true`). Review the
[main server policy](https://dev.overpass-api.de/overpass-doc/en/preface/commons.html)
and [Private.coffee terms](https://overpass.private.coffee/) before use. The latter
restrict military and critical infrastructure uses. A failure skips all three OSM layers.
Caches are per endpoint and `data_version`. Local and non-cacheable sources bypass them.
For heavy or commercial use, point a `GwTileProvider` (kind *Vector*) at your own or a
paid Overpass server and save it in `res://groundwork_providers/`.

## Providers

| Provider | Kind | Coverage | Best resolution | Notes |
|---|---|---|---|---|
| Terrain Tiles (AWS, Terrarium) | elevation | global | z15 (~3.9 m at 35°N) | Mixed sources (SRTM, 3DEP, EU-DEM, …) |
| Mapterhorn | elevation | global | z16, 512 px (~1 m at 35°N) | Open data; resolution depends on the region ([sources](https://mapterhorn.com/attribution)) |
| GSI DEM1A | elevation | Japan, partial | z17 (1 m) | Lidar areas only |
| GSI DEM5A | elevation | Japan, partial | z15 (5 m) | |
| GSI DEM10B | elevation | Japan | z14 (10 m) | |
| GSI seamless aerial photo | imagery | Japan | z14–18 | [GSI Tiles](https://maps.gsi.go.jp/development/ichiran.html). Include © Axelspace for areas containing GRUS imagery. |
| OpenStreetMap, GSI pale map | basemap | — | — | Dock background only, never baked into imports |
| Overpass API (overpass-api.de, private.coffee mirror) | buildings, roads, water | global | — | OpenStreetMap data, ODbL |

Where a provider has no tile at the chosen zoom (outside its high-resolution areas, or
partial coverage), the tile is cut from the closest lower zoom level instead; anything
still missing is interpolated. Providers with 512 px tiles (`GwTileProvider.tile_size`)
are used at full resolution.

The plan allows 5,000 remote tiles (warning above 2,000). The same limit applies
to new download jobs across elevation, missing tiles’ parents and imagery, excluding retries.
The terrain estimate includes meshes, LOD, collision and imagery. The default budget is
2,048 MiB (`GwImportRequest.terrain_budget_mib`). It excludes OSM and is an estimate,
not a measured peak. Water is skipped with a warning above 1.5 million vertices.
Reduce detail or split large areas.

A global imagery preset is not included yet: we only ship sources whose terms clearly
allow embedding in games. You can add your own provider by saving a `GwTileProvider`
resource (URL template `https://…/{z}/{x}/{y}.png`, zoom range, attribution) in
`res://groundwork_providers/`. For keys, use `{key}` in the URL and set
*Editor Settings → groundwork/api_keys/<provider id>* — keys never go into project files.

## Attribution is required

Every provider requires credit wherever its data is shown. Each import writes the exact
text to `ATTRIBUTION.md` and `GwGeoReference.attribution`, and adds an on-screen label.
If you remove the label, put the attribution in your game's credits. Check each
provider's terms (linked in `ATTRIBUTION.md`) before commercial use.

For public use of rendered buildings, roads or water, display
[© OpenStreetMap contributors · Open Database License (ODbL)](https://www.openstreetmap.org/copyright).
The default overlay opens full **Map credits**. When using mouse capture or a custom UI,
make the same details accessible in your menu via `get_attribution()`.
See the [game attribution guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines#Computer_games_and_simulations).

Rendered meshes typically qualify as a [Produced Work](https://osmfoundation.org/wiki/Licence/Community_Guidelines/Produced_Work_-_Guideline).
Check [ODbL sections 4.2–4.6](https://opendatacommons.org/licenses/odbl/1-0/) before
shipping raw JSON, extractable datasets or modified databases. Public use of a derivative
database or works based on it may require share-alike licensing and machine-readable
data or changes. This does not automatically extend to the game's source code.

## Scripting

The dock is a thin UI over the core API, which also works from your own tool scripts:

```gdscript
var req := GwImportRequest.new()
req.bbox = GwGeoBBox.from_sw_ne(35.65, 139.69, 35.68, 139.72)
req.import_name = "shibuya"
req.output_dir = "res://geo/"
req.elevation_provider = GwProviderRegistry.find("terrarium_aws")
req.imagery_provider = GwProviderRegistry.find("gsi_seamlessphoto")
req.target_resolution_m = 10.0
req.include_buildings = true
req.include_roads = true

var builder := GwWorldBuilder.new()
builder.progress.connect(func(stage, done, total): print(stage, " ", done, "/", total))
var result: GwImportResult = await builder.build(req)
if result.ok:
	print(result.scene_path, result.warnings)
else:
	push_error(result.error_message)
```

`GwWorldBuilder.build_nodes(req)` returns the scene in memory without writing files.

### Export to glTF

The dock's **Export glTF…** button (after an import), or from code:

```gdscript
var scene := (load("res://geo/shibuya/shibuya.tscn") as PackedScene).instantiate()
GwGltfExporter.export_scene(scene, "user://shibuya.glb")
scene.free()
```

Terrain (full detail), buildings, roads and water are exported with embedded textures;
collision, coarser LOD levels and the attribution label are left out. Keep crediting the
data providers wherever the exported file is used.

### Loading places at runtime

`GwTerrainLoader` builds a scene while the game runs, without writing files (tiles are
cached in `user://`). See `demo/runtime.tscn`.

```gdscript
var loader := GwTerrainLoader.new()
loader.request = GwTerrainLoader.request_around(35.3606, 138.7274, 2000.0)
add_child(loader)
var result: GwImportResult = await loader.build()
if result.ok:
	var h := loader.scene_root.sample_elevation(Vector2.ZERO)
```

Show the data attribution (`loader.scene_root.get_attribution()`) in your game.

For distribution, bake scenes in the editor. Runtime downloads go directly from
each game to each selected provider. Review tile terms individually. Avoid depending on
[public Overpass instances](https://dev.overpass-api.de/overpass-doc/en/preface/commons.html)
as a game backend. Choose your own or a contracted service for live data.

Downloads identify your game with a User-Agent made from the project name and version
(`application/config/name` and `application/config/version`). Set `loader.user_agent`
to add a contact address, e.g. `"MyGame/1.2 (+https://example.com)"`.

## Settings

| Where | Key | |
|---|---|---|
| Editor Settings | `groundwork/network/concurrency` | parallel downloads (default 6) |
| Editor Settings | `groundwork/geocoder/enabled` | opt in to place search (off by default) |
| Editor Settings | `groundwork/geocoder/endpoint` | Nominatim-compatible HTTPS search URL, including the search path and no query string (empty by default). HTTP is also accepted on localhost. |
| Editor Settings | `groundwork/api_keys/<id>` | per-provider API keys |
| Project Settings | `groundwork/defaults/*` | default providers, resolution, output folder |
| Project Settings | `groundwork/log_level` | console log level; the full log of the last import is in `user://groundwork_last_import.log` |

Downloaded tiles are cached in `user://groundwork_cache/` (per project); the dock shows
its size and can clear it.

Coordinates and tile numbers are parsed locally. To search by name, configure both
geocoder settings. Pressing Enter sends the name to the displayed service. Avoid personal
or confidential information. The [public Nominatim policy](https://operations.osmfoundation.org/policies/nominatim/)
limits the entire application to one request per second across users. Local throttling and
caching cannot enforce this across devices. Use a shared rate-limited proxy with caching
or another compatible service when needed.

Before reporting a bug, redact locations and queries from screenshots, the last import log,
`import_request.tres` and `ATTRIBUTION.md`. Never attach API keys or cached responses.

## Roadmap

- **Next**: pitched roofs, land use, GeoTIFF / GeoJSON import, more export adapters
  (Terrain3D, HTerrain), coordinates in other projections (UTM, Japan plane rectangular).

## Development

The repository root is a Godot project. `demo/main.tscn` walks around an area imported
as `demo`; `demo/runtime.tscn` downloads a place while the game runs.

```bash
./tools/install_gdunit4.sh
godot --headless --path . --import
godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -a res://addons/groundwork/tests/unit
```

Unit tests are offline (synthetic tiles). With network access you can also run the editor
integration test, which drives the dock through a real import:

```bash
godot --headless --editor --path . -- --groundwork-selftest
```

Lint and format with [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) 4.x:
`gdlint addons/groundwork demo tools` and `gdformat --check addons/groundwork demo tools`.
After `git config core.hooksPath tools/hooks`, both run on the staged files before each
commit.

Commit messages follow [Conventional Commits](https://www.conventionalcommits.org/)
(`feat:`, `fix:`, `docs:`, …).

### Manual releases

Update `version` in `addons/groundwork/plugin.cfg` and the version in
`DEFAULT_USER_AGENT` in `addons/groundwork/core/tile_fetcher.gd` together.
Record the changes in `CHANGELOG.md`, then tag the release commit with the
same version (e.g. `1.0.3`) and publish the release on GitHub.

## License

Code: see [LICENSE](LICENSE). Geographic data in generated output is licensed by its
providers (see each import's `ATTRIBUTION.md`).
