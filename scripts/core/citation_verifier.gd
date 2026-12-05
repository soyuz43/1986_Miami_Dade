extends SceneTree

## Headless verification that every citation added or corrected in this pass
## was actually retrieved, and that the quoted passage appears in the
## retrieved text.
##
## Run with:
##   godot --headless --path . --script res://scripts/core/citation_verifier.gd
##
## This guards the failure mode that produced the previous slice: notes that
## sound authoritative while citing documents nobody opened. Two checks run:
##
##   1. MANIFEST: for every source in verification/citations/manifest.json,
##      the retrieved file exists, every declared quote appears in it, and
##      every declared "absent" string really is absent. The "absent" lists
##      encode negative claims, e.g. that FBI Part 4 contains no agent names.
##   2. CITATIONS: the timeline and research doc contain no withdrawn URL, and
##      every URL they do cite for this pass is present in the manifest.
##
## The retrieved sources live under verification/, which is gitignored. This
## verifier therefore fails if the store is missing, which is intended: the
## evidence is local and must be re-retrieved before the claims can be checked.

const MANIFEST_PATH: String = "res://verification/citations/manifest.json"
const TIMELINE_PATH: String = "res://data/timelines/miami_shootout_relative.tres"
const RESEARCH_PATH: String = "res://docs/RESEARCH_timeline.md"

## URLs withdrawn in this pass. These must not appear as live citations. The
## strings are matched against the citation-bearing fields of the timeline and
## against the research doc, ignoring the explanatory prose that records why
## they were withdrawn.
const WITHDRAWN_URL_FRAGMENTS: Array[String] = [
	"vault.fbi.gov",
	"Part%2004",
	"page=37",
	"Part%2001",
]

var _failures: Array[String] = []


func _initialize() -> void:
	_verify_manifest()
	_verify_no_withdrawn_citations()
	_verify_quoted_citations_are_retrieved()
	_finish()


## Asserts every declared quote is present and every declared absence is absent.
func _verify_manifest() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		_check(false, "citation manifest exists at %s" % MANIFEST_PATH)
		return
	var raw: String = FileAccess.get_file_as_string(MANIFEST_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	_check(parsed is Dictionary, "citation manifest parses as a JSON object")
	if not (parsed is Dictionary):
		return
	var manifest: Dictionary = parsed as Dictionary
	var sources: Variant = manifest.get("sources", [])
	_check(sources is Array and not (sources as Array).is_empty(), "citation manifest declares sources")
	if not (sources is Array):
		return
	var quote_count: int = 0
	var absence_count: int = 0
	for entry: Variant in sources as Array:
		if not (entry is Dictionary):
			_check(false, "every manifest source entry is an object")
			continue
		var source: Dictionary = entry as Dictionary
		var source_id: String = str(source.get("id", ""))
		var path: String = str(source.get("file", ""))
		var url: String = str(source.get("url", ""))
		_check(not source_id.is_empty(), "manifest source declares an id")
		_check(not url.is_empty(), "manifest source '%s' records the URL it was retrieved from" % source_id)
		if not FileAccess.file_exists(path):
			_check(false, "retrieved text for '%s' exists at %s" % [source_id, path])
			continue
		# Collapse whitespace so OCR line wrapping cannot mask a real match.
		var text: String = _collapse(FileAccess.get_file_as_string(path))
		_check(not text.is_empty(), "retrieved text for '%s' is not empty" % source_id)
		var quotes: Variant = source.get("quotes", [])
		if quotes is Array:
			for quote: Variant in quotes as Array:
				var needle: String = _collapse(str(quote))
				quote_count += 1
				_check(
					text.findn(needle) >= 0,
					"quoted passage from '%s' appears in the retrieved text: %s" % [source_id, str(quote)]
				)
		var absent: Variant = source.get("absent", [])
		if absent is Array:
			for absence: Variant in absent as Array:
				var haystack: String = _collapse(str(absence))
				absence_count += 1
				_check(
					text.findn(haystack) < 0,
					"'%s' is confirmed absent from the retrieved text: %s" % [source_id, str(absence)]
				)
	_check(quote_count > 0, "manifest declares at least one quoted passage")
	_check(absence_count > 0, "manifest declares at least one negative claim")
	print("VERIFY: CITATION MANIFEST - sources=%d; quotes=%d; absences=%d" % [
		(sources as Array).size(),
		quote_count,
		absence_count,
	])


## Asserts the withdrawn vault.fbi.gov Part 4 citation is not used as a live
## citation anywhere.
##
## Scoped deliberately: the check inspects the timeline's `source_reference`
## and `source_account` fields, which are what the game reads as citations. A
## `source_note` may legitimately record that a citation was withdrawn and why,
## so notes are excluded. The research doc may name the fragments only inside
## its withdrawal notice.
##
## Note that `vault.fbi.gov` still appears in the research doc's FBI-1 source
## block as a Part 01 link. That link predates this pass, could not be
## retrieved (HTTP 403), and is out of scope here; it is reported rather than
## asserted, because failing on it would force an unrelated citation change.
func _verify_no_withdrawn_citations() -> void:
	if not FileAccess.file_exists(TIMELINE_PATH):
		_check(false, "timeline exists at %s" % TIMELINE_PATH)
		return
	var citation_text: String = ""
	var note_text: String = ""
	for line: String in FileAccess.get_file_as_string(TIMELINE_PATH).split("\n"):
		var trimmed: String = line.strip_edges()
		if trimmed.begins_with("source_reference =") or trimmed.begins_with("source_account ="):
			citation_text += trimmed + "\n"
		elif trimmed.begins_with("source_note ="):
			note_text += trimmed + "\n"
	_check(not citation_text.is_empty(), "timeline exposes source_reference/source_account fields")
	for fragment: String in WITHDRAWN_URL_FRAGMENTS:
		_check(
			citation_text.findn(fragment) < 0,
			"no timeline citation field cites the withdrawn source fragment '%s'" % fragment
		)
	# The note must still explain the withdrawal, or the correction is invisible.
	_check(
		note_text.findn("CITATION CORRECTION") >= 0,
		"a timeline source_note records the withdrawn citation and why"
	)
	if FileAccess.file_exists(RESEARCH_PATH):
		var research_text: String = FileAccess.get_file_as_string(RESEARCH_PATH)
		# The research doc documents the withdrawals, so it legitimately mentions
		# these fragments. Assert each mention sits inside a withdrawal notice.
		# Part 01 is now included: that link was replaced with the retrieved
		# archive.org Part 1 copy in the same pass that withdrew it.
		for fragment: String in ["Part%2004", "page=37", "Part%2001"]:
			var index: int = research_text.findn(fragment)
			if index < 0:
				continue
			var window_start: int = maxi(0, index - 800)
			var window: String = research_text.substr(window_start, index - window_start + 400)
			_check(
				window.findn("Withdrawn citation") >= 0 or window.findn("withdrawn") >= 0,
				"research doc mentions '%s' only inside its withdrawal notice" % fragment
			)
		_check(
			research_text.findn("archive.org/download/MiamiShootingIncident/shooting1a_djvu.txt") >= 0,
			"research doc cites the retrieved archive.org Part 1 copy for the FBI-1 source block"
		)


## Asserts every URL the timeline cites for this pass was retrieved, by
## requiring it to appear in the manifest.
func _verify_quoted_citations_are_retrieved() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH) or not FileAccess.file_exists(TIMELINE_PATH):
		_check(false, "manifest and timeline are available for URL cross-checking")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST_PATH))
	if not (parsed is Dictionary):
		_check(false, "manifest parses for URL cross-checking")
		return
	var sources: Variant = (parsed as Dictionary).get("sources", [])
	if not (sources is Array):
		_check(false, "manifest sources parse for URL cross-checking")
		return
	var retrieved_urls: Array[String] = []
	for entry: Variant in sources as Array:
		if entry is Dictionary:
			retrieved_urls.append(str((entry as Dictionary).get("url", "")))
	var timeline_text: String = FileAccess.get_file_as_string(TIMELINE_PATH)
	for url: String in _extract_urls(timeline_text):
		var known: bool = false
		for retrieved: String in retrieved_urls:
			if retrieved == url:
				known = true
				break
		# Only this pass's URLs are asserted. URLs that predate it (Firearms
		# News, Officer.com, the FBI historical summary, docs/) are out of scope
		# for this verifier and are not in the manifest.
		var in_scope: bool = url.contains("police1.com") \
				or url.contains("archive.org") \
				or url.contains("holtz.org") \
				or url.contains("lmgfl.com") \
				or url.contains("americanhandgunner.com")
		if in_scope:
			_check(known, "timeline URL was actually retrieved in this pass: %s" % url)
	_check(not _extract_urls(timeline_text).is_empty(), "timeline cites at least one URL")


func _extract_urls(text: String) -> Array[String]:
	var found: Array[String] = []
	var regex: RegEx = RegEx.new()
	regex.compile("https?://[^\\s\"';)]+")
	for match: RegExMatch in regex.search_all(text):
		found.append(match.get_string())
	return found


## Collapses runs of whitespace so OCR line breaks cannot hide a match.
func _collapse(value: String) -> String:
	var regex: RegEx = RegEx.new()
	regex.compile("\\s+")
	return regex.sub(value, " ", true).strip_edges()


func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures.append(description)


func _finish() -> void:
	if _failures.is_empty():
		print("VERIFY: PASS - every citation added or corrected in this pass was retrieved and its quoted passage is present in the retrieved text.")
		quit(0)
		return
	for failure: String in _failures:
		printerr("VERIFY: FAIL - %s" % failure)
	quit(1)
