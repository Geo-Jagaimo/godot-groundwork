# Godot-Groundwork

[English](README.md) · **日本語** · Godot 4.4 以降 · GDScript · [MIT](LICENSE)

**Godot の地図上で範囲を選び、実在する場所を 3D シーンに取り込めます。** 標高から地形メッシュとコリジョンを作り、航空写真や OpenStreetMap（OSM）の建物・道路・水域を重ねられます。生成したシーンはゲームに組み込んだり、glTF で書き出したりできます。

| 富士山頂周辺 · 3 km 四方 | 渋谷駅周辺 · 建物と道路 |
| --- | --- |
| ![航空写真を貼った富士山の火口と斜面](docs/preview.png) | ![渋谷駅周辺の航空写真に重ねた建物と道路のメッシュ](docs/preview_osm.png) |

<sub>国土地理院の[地理院タイル](https://maps.gsi.go.jp/development/ichiran.html)を加工して作成。標高は富士山が DEM10B、渋谷が DEM5A。写真はどちらも全国最新写真（シームレス）。渋谷の建物・道路は [© OpenStreetMap contributors（ODbL）](https://www.openstreetmap.org/copyright)。</sub>

[最初の取り込み](#最初の取り込み) · [地形と街の設定](#地形と街の設定) · [再取り込み](#再取り込み) · [スクリプト](#スクリプト) · [配布と出典](#配布と出典) · [通信と設定](#通信と設定) · [困ったときは](#困ったときは) · [開発](#開発)

## 最初の取り込み

### アドオンを入れる

- **既存のプロジェクトで使う**　[最新版の godot-groundwork.zip をダウンロード](https://github.com/Geo-Jagaimo/godot-groundwork/releases/latest/download/godot-groundwork.zip)して展開し、`addons/groundwork/` をプロジェクトにコピーします。`res://addons/groundwork/plugin.cfg` があれば正しい配置です。配布用 ZIP の生成中は[開発版の ZIP](https://github.com/Geo-Jagaimo/godot-groundwork/archive/refs/heads/main.zip) も利用できます。
- **デモで歩いてみる**　`git clone https://github.com/Geo-Jagaimo/godot-groundwork.git` を実行し、リポジトリ直下の `project.godot` を開きます。配布 ZIP にはデモ、テスト、開発ツールは含まれません。

**プロジェクト → プロジェクト設定 → プラグイン** で **Godot-Groundwork** を有効にすると、右側に **Geo** ドックが開きます。Godot 標準ノードを使うため、GDAL や追加のアドオンは不要です。同梱の配信先から地図や地形を初めて取得するときはネット接続が必要です。

> **先にデモを試すには**　クローンしたプロジェクトで `demo/runtime.tscn` を開き、F6 を押します。富士山周辺の標高データを取得して地表にプレイヤーを配置します。この方法ではシーンファイルを保存しません。

### 富士山の地形を作る

1. **Geo** の検索欄に `35.3606, 138.7274` を入力し、Enter を押します。地図はドラッグで移動、ホイールで拡大・縮小できます。
2. 山頂を囲むように **Shift + ドラッグ** し、ドックに表示される選択範囲の幅と高さを目安に約 1.5 km 四方を選びます。枠の内側をドラッグすると移動、辺や角をドラッグするとサイズ変更、Shift + クリックで解除できます。
3. **Name** を `demo`、**Output** を `res://geo/` にします。**Elevation** は **GSI DEM10B**、**Resolution** は **10 m**、**Imagery** は **GSI Aerial Photo**、**Imagery zoom** は **+1** に設定します。**Collision** はオン、OSM の 3 項目はオフのままにします。
4. 枚数とメモリの見積もりを確認して **Import** を押します。保存が始まるまではキャンセルできます。完了後、**Open Scene** で `res://geo/demo/demo.tscn` を開くか、別のシーンを開いて **Add to Current Scene** で配置します。

**デモを実行するには**　クローンしたプロジェクトで F5 を押すと、`demo/main.tscn` が先ほどの地形を読み込み、中央の地表から 2 m 上にプレイヤーを配置します。WASD で移動、マウスで視点操作、Shift で走る、Space でジャンプ、F で飛行切り替え、Esc でマウスを解放できます。

生成した地形シーンにプレイヤー、カメラ、照明は含まれません。自分のゲームでは、これらを親シーンに置き、地形を子シーンとして追加すると再取り込みが簡単です。

## 地形と街の設定

### データを選ぶ

| ドックの項目 | 同梱のプロバイダー ID | 用途と範囲 |
| --- | --- | --- |
| Elevation | `terrarium_aws` | 既定の Terrain Tiles。全球、最大 z15 |
| Elevation | `mapterhorn` | 全球、512 px タイル、最大 z16。元データの細かさは地域によって異なります |
| Elevation | `gsi_dem10b` / `gsi_dem5a` / `gsi_dem1a` | 日本の 10 m / 5 m / 1 m DEM。最大 z14 / z15 / z17。5A と 1A は一部地域のみ |
| Imagery | `gsi_seamlessphoto` | 日本の全国最新写真、z14〜18。**None** では標高に応じて地形を着色 |
| Overpass | `overpass_main` / `overpass_private_coffee` | 選択した OSM レイヤーを取得。予備の送信先は既定で無効 |
| 検索欄横の背景地図 | `osm_standard` / `gsi_pale` | Geo ドックの表示専用。生成した地形のテクスチャには使いません |

**街を作る例**　`35.6595, 139.7005` で渋谷駅周辺に移動し、まずは約 500 m 四方を選びます。出力名を `shibuya` に変え、必要なレイヤーだけを有効にしてください。

- **Buildings** は建物の輪郭を押し出して平屋根を作ります。高さは `height`、`building:levels` × 3 m、**Default height**（既定 6 m）の順で決まります。**Collision** がオンなら建物にもコリジョンが付きます。
- **Roads** は道路種別ごとの帯を地形に沿わせます。橋も地形に沿い、交差点は重なります。トンネルや地下道は除外します。道路自体にコリジョンはありません。`GwImportRequest.road_widths` で `highway` タグの値ごとに幅（m）を指定できます。
- **Water** は湖や池などを面、川や運河などの線形データを帯で表現します。水域にもコリジョンはありません。

### 負荷を調整する

選択枠の中心が地形の水平方向の原点になります。地形は**標高タイルの境界まで広がる**ため、枠の外側も生成されます。OSM の問い合わせには選択枠を使います。

**Collision** をオンにすると、地形には `HeightMapShape3D`、建物には `ConcavePolygonShape3D` を使います。地形のコリジョンは選んだメッシュの細かさに対応し、遠景の表示が切り替わっても変化しません。

| 減らしたいもの | 調整する項目 |
| --- | --- |
| 標高タイル数・標高グリッド | **Resolution** の値を大きくします。指定した間隔に近いズームが選ばれます |
| 画像の取得量・テクスチャ容量 | **Imagery zoom**（既定 +2）を下げるか、**Imagery** を **None** にします。全国最新写真は最低でも z14 です |
| 地形の三角形数 | **Mesh detail** を **Full** から **1/2** か **1/4** にします。取得後に標高を間引くので、元のタイル枚数は変わりません |
| 遠景の描画負荷 | **Distance LOD** で距離に応じて切り替える粗いメッシュを 0〜3 段追加します（既定 2 段）。段数を増やすと保存容量も増えます |
| 地形の分割数 | **Chunk size** を 64、128（既定）、256 セルから選びます。大きいほどチャンク数は減り、1 枚のテクスチャは大きくなります |

<details>
<summary>取り込みの上限と警告</summary>

- 選択範囲の各辺は最大 50 km、間引き前の標高グリッドは各辺 16,384 サンプルまでです。20 km 超、中心緯度の絶対値が 60° 超、地形が 1,000 万三角形超のときは警告が出ます。
- 地形のメモリ予算は既定で 2,048 MiB（`GwImportRequest.terrain_budget_mib`）。標高、メッシュ、LOD、コリジョン、画像などの概算で、OSM は対象外です。実際のピーク使用量は環境によって異なります。
- 計画上のリモートタイルは 2,000 枚超で警告、5,000 枚が上限です。実行時にも標高・欠損補完用の親タイル・画像を合わせて新規取得を 5,000 件に制限します。キャッシュ利用と再試行は件数に含めません。
- OSM は 1 回の選択範囲が 25 km² までです。水域の生成が 150 万頂点の予算を超えると、警告を出して水域を省きます。

</details>

## 再取り込み

出力先は `<Output>/<Name>/` です。富士山の例では `res://geo/demo/` になります。**生成フォルダは隠しファイルを含めて一緒に管理**してください。

| ファイル・フォルダ | 内容 |
| --- | --- |
| `demo.tscn` | `GwSceneRoot`（`Node3D`）。`Terrain` と、データがある場合は `Buildings`、`Roads`、`Water` を含む |
| `heightfield.res` / `georef.tres` | 高さのグリッド、地理座標との対応、出典 |
| `terrain/` | チャンクごとのメッシュ、LOD、コリジョン、画像。エディタでは通常 mipmap 付きで PNG をインポート。エディタ外のコマンドライン実行では `.res` として保存 |
| `buildings/` / `roads/` / `water/` | 有効なレイヤーのメッシュとマテリアル、建物のコリジョン |
| `import_request.tres` | 再利用できる `GwImportRequest`。上書き許可は保存されません |
| `.groundwork-files.json` | 更新・削除してよい生成ファイルを判定するためのパスとハッシュ |
| `ATTRIBUTION.md` | 選択範囲、出典、利用条件へのリンク |

デモ用リポジトリでは `/geo/` が Git の管理対象から外れています。生成物も共有する場合はプロジェクトの `.gitignore` を確認してください。

同じ **Output** と **Name** で再度 **Import** し、上書きを確認します。スクリプトからは保存済みのリクエストを読み込み、今回の実行で `req.overwrite = true` を指定します。

- **編集を残す**　建物・道路・水域の `*_material.tres` は再利用されます。地形への追加オブジェクトや独自の処理は親シーンに置いてください。
- **上書きが止まったら**　更新先が手編集済み、または旧版の出力などで生成記録がない場合、書き込み前に停止します。新しい名前で取り込み、必要な編集を移してください。不要になった生成ファイルはシーンの保存成功後に、未変更のものだけを整理します。
- **保存が失敗したら**　更新前の一時コピーからの復元を試みます。復元できない場合は警告にバックアップの場所が表示されます。コピー分の空き容量を確保してください。強制終了や停電後の自動復旧には対応していません。

## スクリプト

### 緯度・経度から地表に配置する

選択範囲の中心がローカル XZ の原点です。Web メルカトルを中心緯度で補正してメートルに近似し、**+X が東、−Z が北、+Y が標高（m）** です。中央の地表の Y は `world.sample_elevation(Vector2.ZERO)` で取得できます。

```gdscript
func place_marker(world: GwSceneRoot, marker: Node3D) -> void:
	marker.global_position = world.geo_to_global(35.3606, 138.7274)
	var lat_lon := world.global_to_geo(marker.global_position)
	print(lat_lon[0], ", ", lat_lon[1])
```

`world` には富士山の `GwSceneRoot`、`marker` には目印として使う `Node3D` を渡します。どちらもシーンツリーに追加してから呼び出してください。`geo_to_global()` は標高を省略すると地表の高さを使います。地形のローカル座標で扱う場合は `geo_to_local()` と `local_to_geo()` を使います。範囲外を指定すると、最寄りのグリッド端の標高が返ります。

### ファイルに保存する

次の例は富士山の山頂を中心に 1,500 m 四方を指定します。`GwImportPlan` でダウンロード前に検証し、`GwWorldBuilder.build()` で `res://geo/demo/demo.tscn` を作ります。すでに `demo` がある場合は `import_name` を変えてください。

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

`res://import_fuji.gd` として保存し、プロジェクト直下で実行します。

```bash
godot --headless --path . --import
godot --headless --path . --script res://import_fuji.gd
```

同梱プリセットと既定のメッシュ設定での見積もりは、標高 2 枚、写真 8 枚、8 チャンク、地形メモリ約 35 MiB です。南西端と北東端を直接指定するには `req.bbox = GwGeoBBox.from_sw_ne(south, west, north, east)` を使います。

### ゲーム中に生成する

`Node3D` に次のスクリプトを付けると、`GwTerrainLoader` が地形を子シーンとして追加します。シーンファイルは保存せず、タイルキャッシュとログは `user://` に書き込みます。カメラとプレイヤーを含む例は `demo/runtime.tscn` です。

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

自分でノードを管理する場合は `GwWorldBuilder` と `GwImportResult` を用意し、`await builder.build_nodes(req, result)` を呼びます。成功時は返された `GwSceneRoot` をツリーに追加し、失敗時は `null` と `result.error_message` を確認します。

## 配布と出典

ゲームに同梱する場合は、エディタで事前にシーンを生成し、参照先のリソースと `addons/groundwork/` をプロジェクトに残してください。実行時取得では各プレイヤーの端末が配信先に直接接続します。

**他の 3D ツールで使う**　取り込み完了後に **Export glTF…** を選び、`.glb` または `.gltf` を保存します。スクリプトでは `GwGltfExporter.export_scene(world, "user://demo.glb")` が `Error` を返します。最高詳細の地形、建物、道路、水域、マテリアルとテクスチャが対象です。コリジョン、粗い LOD、出典ラベルは含まれません。

**出典を表示する**　アドオンのコードは [MIT ライセンス](LICENSE) です。取り込んだ地理データには各提供元の条件が適用されます。`ATTRIBUTION.md` を確認し、ゲームでは既定の **Map credits** を使うか、`world.get_attribution()` の内容をメニューやクレジットから読めるようにしてください。glTF の利用先にも出典を引き継ぎます。

- **標高・写真**　[Terrain Tiles の出典](https://github.com/tilezen/joerd/blob/master/docs/attribution.md)、[Mapterhorn の地域別出典](https://mapterhorn.com/attribution)、[地理院タイル一覧](https://maps.gsi.go.jp/development/ichiran.html) で実際に使う範囲を確認してください。GRUS 画像を含む範囲では © Axelspace も併記します。
- **OSM**　表示例は [© OpenStreetMap contributors · Open Database License（ODbL）](https://www.openstreetmap.org/copyright) です。[ゲームでの表示方法](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines#Computer_games_and_simulations) と [生成物の判定指針](https://osmfoundation.org/wiki/Licence/Community_Guidelines/Produced_Work_-_Guideline) を確認してください。元の JSON や抽出可能なデータの再配布、派生データベースやそれに基づく生成物の公開利用には、継承許諾や機械可読なデータ・変更内容の提供などの条件が関わります。[ODbL 4.2〜4.6](https://opendatacommons.org/licenses/odbl/1-0/) を参照してください。

## 通信と設定

**地名検索**　`緯度, 経度` と `z/x/y` はローカルで解析します。地図を移動すると背景タイルの取得が発生する場合があります。地名検索は既定で無効です。利用する場合は **エディタ設定** の `groundwork/geocoder/endpoint` に Nominatim 互換の HTTPS 検索 URL（検索パスまで、クエリ文字列なし）を設定し、`groundwork/geocoder/enabled` を有効にします。`localhost` と `127.0.0.1` では HTTP も使えます。Enter で表示中の送信先に地名を送るため、個人情報・機密情報は入力しないでください。

[公開 Nominatim の上限](https://operations.osmfoundation.org/policies/nominatim/) はアプリの全利用者を合算して毎秒 1 件です。端末内の間隔制御とキャッシュだけでは合算できません。必要に応じて共有プロキシや別のサービスを利用してください。

**OSM の取得**　選択範囲とレイヤーを 1 つのクエリにまとめ、キャッシュにない場合に **Overpass** の送信先に問い合わせます。送信頻度の制限を受けた場合は再試行することがあります。**On failure** で予備を指定した場合のみ、その送信先も使います。スクリプトでは `osm_fallback_provider` と `osm_use_fallbacks = true` を併用します。[overpass-api.de](https://dev.overpass-api.de/overpass-doc/en/preface/commons.html) に配布ゲームの運用を依存させず、実行時取得には自前または契約したサービスを検討してください。[Private.coffee](https://overpass.private.coffee/) は軍事関連や重要インフラなどでの利用を制限しています。

<details>
<summary>独自プロバイダー、API キー、キャッシュと既定値</summary>

- `GwTileProvider` リソースを `res://groundwork_providers/` に保存し、**Reload Providers** を押します。`id`、`kind`、`url_template`、ズーム範囲、出典、利用条件の URL を設定します。同じ ID は同梱プリセットを置き換えます。タイル URL の例は `https://example.org/{z}/{x}/{y}.png` です。標高には Terrarium または GSI DEM のデコーダーが必要です。[OSM 標準タイル](https://operations.osmfoundation.org/policies/tiles/) は背景表示専用です。
- API キーが必要なタイルには `requires_api_key` と URL の `{key}` を使います。ドックでは **エディタ設定** の `groundwork/api_keys/<id>`、スクリプトでは `builder.api_keys` で指定します。キーをプロバイダーの URL に直接保存しないでください。
- **エディタ設定** の `groundwork/network/concurrency` は取り込み時の同時取得数です（既定 6）。**プロジェクト設定** の `groundwork/defaults/` 配下に `elevation_provider`、`imagery_provider`、`target_resolution_m`、`output_dir` があります。コンソールのログレベルは `groundwork/log_level` で設定します。
- **Clear Cache** は `user://groundwork_cache/` を消去します。同梱 Overpass の応答は原則 7 日間、取得先・`data_version`・クエリごとに保存します。ローカルファイルとキャッシュ禁止の取得先は対象外です。
- `GwTerrainLoader` はプロジェクト名とバージョンから User-Agent を作ります。連絡先を含める場合は `loader.user_agent` を指定してください。

</details>

## 困ったときは

| 症状 | 確認すること |
| --- | --- |
| **Import** を押せない | ドックの赤いエラーを確認します。出力先には `res://` 配下の通常のフォルダを使い、親ディレクトリ参照やシンボリックリンクを避けてください |
| 標高が欠ける | 最大 4 段下のズームまで親タイルを探します。欠損部分は周囲から補間し、補間しきれない部分は最低標高で埋めます。選択範囲に有効な標高がなければ別の標高データを選んでください |
| 写真や街が表示されない | 画像が全て欠けると標高色になります。Overpass の取得失敗時は地形だけでも取り込みを続けます。成功時も警告を確認してください |
| F5 で地形が見つからない | デモが探すパスは `res://geo/demo/demo.tscn` です。別の名前で取り込んだ場合は `demo/main.tscn` のルートの `terrain_scene` を変更します |

直近のログは `user://groundwork_last_import.log` にあります。不具合報告の前に、ログ、スクリーンショット、`import_request.tres`、`ATTRIBUTION.md` の地点や検索語を伏せてください。API キーやキャッシュの中身は添付しないでください。

## 開発

<details>
<summary>テスト、コードスタイル、手動リリース</summary>

クローンしたリポジトリ直下で実行します。CI は Godot 4.4.1 と [gdtoolkit](https://github.com/Scony/godot-gdscript-toolkit) 4.5.0 を使います。`godot` を PATH に通し、Python の仮想環境で `python3 -m pip install gdtoolkit==4.5.0` を実行してください。gdUnit4 のインストールスクリプトは開発用の `addons/gdUnit4/` を入れ替えます。導入後の単体テストはオフラインで実行できます。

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

エディタ統合テストにはネット接続が必要です。富士山のデータを取得して `res://geo/selftest/` に書き込むので、この名前はテスト用に空けておいてください。

```bash
godot --headless --editor --path . -- --groundwork-selftest
```

`git config core.hooksPath tools/hooks` でコミット前の検査を有効にできます。コミットメッセージは [Conventional Commits](https://www.conventionalcommits.org/) に従います。

GitHub で `1.0.5` や `v1.0.5` のようなタグを指定し、正式リリースを手動で公開します。リリースノートは **Generate release notes** で生成するか、自分で書けます。公開すると **Sync published release** がタグの内容をもとに `plugin.cfg` と既定の User-Agent に版番号を反映し、`godot-groundwork.zip` をリリースに添付します。GitHub 標準のソースアーカイブにはタグ時点の内容が残ります。

自動作成された PR をマージすると、両方の版番号と `CHANGELOG.md` が `main` に反映されます。リリース本文が空なら、変更履歴用のノートを自動生成します。再実行や過去のリリースへの適用は **Actions → Sync published release → Run workflow** で `main` を選び、実際のタグ名（例 `1.0.4`）を入力します。既存の添付ファイルは上書きしません。公開後のファイル追加と GitHub Actions による PR 作成を許可しておいてください。

</details>
