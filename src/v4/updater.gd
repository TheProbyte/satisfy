extends Node
## Checks GitHub for a newer test build. The repository is public, so the
## latest release can be read without logging in. Android never lets an app
## install itself silently, so "Download" opens the APK in the browser and
## Android asks to confirm the install (the save is kept: same signing key).

const BI = preload("res://src/build_info.gd")
const API := "https://api.github.com/repos/TheProbyte/satisfy/releases/tags/latest-apk"
const APK := "https://github.com/TheProbyte/satisfy/releases/download/latest-apk/tidewater.apk"
const TIMEOUT := 12.0

signal changed

var state := "idle"     # idle | checking | newer | same | older | failed | dev
var remote_build := -1
var remote_version := ""
var detail := ""        # what went wrong (shown in the Menu)
var _http: HTTPRequest


## Read the release JSON: {ok, build, version, sha}. Pure, so it can be tested.
static func parse(text: String) -> Dictionary:
	var d = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY:
		return {"ok": false, "why": "unreadable reply"}
	if d.has("message") and not d.has("name"):
		return {"ok": false, "why": str(d["message"])}
	var words := str(d.get("body", "")) + " " + str(d.get("name", ""))
	var re := RegEx.new()
	re.compile("build=(\\d+)")
	var m := re.search(words)
	if m == null:
		re.compile("#(\\d+)")
		m = re.search(words)
	if m == null:
		return {"ok": false, "why": "no build number in the release"}
	var out := {"ok": true, "build": int(m.get_string(1)), "version": "", "sha": ""}
	var rv := RegEx.new()
	rv.compile("version=([0-9][0-9A-Za-z.\\-]*)")
	var mv := rv.search(words)
	if mv != null:
		out["version"] = mv.get_string(1)
	var rs := RegEx.new()
	rs.compile("\\(([0-9a-f]{7,})\\)")
	var ms := rs.search(str(d.get("name", "")))
	if ms != null:
		out["sha"] = ms.get_string(1)
	return out


## newer / same / older for a parsed release against this build.
static func compare(local_build: int, info: Dictionary) -> String:
	if not info.get("ok", false):
		return "failed"
	var rb: int = info["build"]
	if rb > local_build:
		return "newer"
	return "same" if rb == local_build else "older"


func is_dev() -> bool:
	return BI.BUILD <= 0


func check() -> void:
	if state == "checking":
		return
	if is_dev():
		state = "dev"
		detail = ""
		changed.emit()
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = TIMEOUT
		add_child(_http)
		_http.request_completed.connect(_on_done)
	state = "checking"
	changed.emit()
	var err := _http.request(API, PackedStringArray(["User-Agent: Tidewater-game", "Accept: application/vnd.github+json"]))
	if err != OK:
		_fail("couldn't start (%d)" % err)


func _on_done(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS:
		_fail("no connection" if result != HTTPRequest.RESULT_TIMEOUT else "timed out")
		return
	if code != 200:
		# 404 happens for a minute while a new build is being published; 403 is
		# GitHub's limit on anonymous checks (60 an hour)
		_fail("GitHub said %d" % code)
		return
	handle(body.get_string_from_utf8())


## Act on a release reply (tests call this with ready-made replies).
func handle(text: String) -> void:
	var info := parse(text)
	if not info["ok"]:
		_fail(info["why"])
		return
	remote_build = info["build"]
	remote_version = info["version"]
	state = compare(BI.BUILD, info)
	detail = ""
	changed.emit()


func _fail(why: String) -> void:
	state = "failed"
	detail = why
	changed.emit()


const PAGE := "https://github.com/TheProbyte/satisfy/releases/tag/latest-apk"


func download() -> void:
	OS.shell_open(APK if OS.get_name() == "Android" else PAGE)


## One line for the Menu.
func summary() -> String:
	var me := "This is build #%d (%s)" % [BI.BUILD, BI.SHA] if not is_dev() else "This is a local build"
	match state:
		"checking":
			return me + ". Checking..."
		"newer":
			return me + ". Build #%d%s is ready!" % [remote_build, (" (v" + remote_version + ")") if remote_version != "" else ""]
		"same", "older":
			return me + ". You have the latest."
		"failed":
			return me + ". Couldn't check: " + detail
		"dev":
			return me + " - it doesn't check for updates."
	return me + "."
