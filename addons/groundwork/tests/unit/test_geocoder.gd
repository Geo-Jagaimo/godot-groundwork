extends GdUnitTestSuite


func test_geocoder_parse() -> void:
	var p := GwGeocoder.parse_coordinates(" 35.681, 139.767 ")
	assert_float(p.lat).is_equal(35.681)
	assert_float(p.lon).is_equal(139.767)
	var t := GwGeocoder.parse_coordinates("15/29105/12903")
	assert_float(t.zoom).is_equal(15.0)
	assert_bool(GwTileMath.lat_lon_to_tile(t.lat, t.lon, 15) == Vector2i(29105, 12903)).is_true()
	assert_bool(GwGeocoder.parse_coordinates("Mount Fuji").is_empty()).is_true()
	assert_bool(GwGeocoder.parse_coordinates("95, 10").is_empty()).is_true()


func test_place_search_requires_explicit_endpoint() -> void:
	var client := GwGeocoder.new()
	assert_bool((await client.search("Mount Fuji")).is_empty()).is_true()
	assert_bool((await client.search("35.0,139.0")).is_empty()).is_false()
	assert_bool(GwGeocoder.valid_endpoint("https://geo.example.org/search")).is_true()
	assert_bool(GwGeocoder.valid_endpoint("http://127.0.0.1:8080/search")).is_true()
	for invalid in [
		"",
		"http://example.org/search",
		"https://user:secret@host/search",
		"https://host/search?q=x"
	]:
		assert_bool(GwGeocoder.valid_endpoint(invalid)).is_false()


func test_place_cache_is_scoped_to_service() -> void:
	var client := GwGeocoder.new()
	for name in ["one", "two"]:
		client.endpoint = "https://%s.invalid/search" % name
		GwGeocoder._cache[client._cache_key("Fuji")] = {"name": name}
	client.endpoint = "https://one.invalid/search"
	assert_str((await client.search("Fuji"))["name"]).is_equal("one")
	assert_bool((await client.search("95, 10")).is_empty()).is_true()
	GwGeocoder._cache.clear()
