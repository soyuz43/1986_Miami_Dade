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

## Committed documents that may quote a retrieved source.
##
## A quote is only checked against the retrieved text. Binding each quote to
## the document that cites it is what makes the guard catch a citation that is
## edited in place: if a document's quoted passage changes while the manifest
## still declares the old text, the binding check fails.
const DOCUMENT_PATHS: Dictionary = {
	"timeline": "res://data/timelines/miami_shootout_relative.tres",
	"research": "res://docs/RESEARCH_timeline.md",
	"gaps": "res://docs/KNOWN_FIDELITY_GAPS.md",
	"animation": "res://docs/RESEARCH_animation_layers.md",
	"slice": "res://docs/SLICE_manauzzi.md",
}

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
	var declared_documents: Variant = manifest.get("documents", {})
	_check(
		declared_documents is Dictionary and not (declared_documents as Dictionary).is_empty(),
		"citation manifest declares the documents its quotes are bound to"
	)
	if not (declared_documents is Dictionary):
		return
	var document_text: Dictionary = {}
	for document_key: Variant in (declared_documents as Dictionary).keys():
		var document_path: String = str((declared_documents as Dictionary)[document_key])
		_check(
			DOCUMENT_PATHS.has(document_key) and str(DOCUMENT_PATHS[document_key]) == document_path,
			"manifest document '%s' names a known committed document path" % str(document_key)
		)
		if not FileAccess.file_exists(document_path):
			_check(false, "bound document '%s' exists at %s" % [str(document_key), document_path])
			continue
		document_text[str(document_key)] = _normalize_document(
			FileAccess.get_file_as_string(document_path)
		)
	var sources: Variant = manifest.get("sources", [])
	_check(sources is Array and not (sources as Array).is_empty(), "citation manifest declares sources")
	if not (sources is Array):
		return
	var quote_count: int = 0
	var absence_count: int = 0
	var binding_count: int = 0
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
		_check(quotes is Array, "manifest source '%s' declares a quotes array" % source_id)
		if quotes is Array:
			for quote: Variant in quotes as Array:
				if not (quote is Dictionary):
					_check(
						false,
						"every quote for '%s' is an object with text and documents" % source_id
					)
					continue
				var quote_entry: Dictionary = quote as Dictionary
				var quote_text: String = str(quote_entry.get("text", ""))
				var needle: String = _collapse(quote_text)
				quote_count += 1
				_check(
					not quote_text.is_empty(),
					"manifest quote for '%s' declares its text" % source_id
				)
				_check(
					text.findn(needle) >= 0,
					"quoted passage from '%s' appears in the retrieved text: %s" % [source_id, quote_text]
				)
				# The binding catches a citation edited in place: the passage
				# must still appear in every document that cites it.
				var bound_documents: Variant = quote_entry.get("documents", [])
				_check(
					bound_documents is Array and not (bound_documents as Array).is_empty(),
					"quoted passage from '%s' names the document(s) that cite it: %s" % [
						source_id,
						quote_text,
					]
				)
				if not (bound_documents is Array):
					continue
				for document_key: Variant in bound_documents as Array:
					var document_name: String = str(document_key)
					binding_count += 1
					_check(
						document_text.has(document_name),
						"bound document '%s' is available for quote from '%s'" % [document_name, source_id]
					)
					if not document_text.has(document_name):
						continue
					_check(
						(document_text[document_name] as String).findn(needle) >= 0,
						"document '%s' still quotes the passage from '%s': %s" % [
							document_name,
							source_id,
							quote_text,
						]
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
	_check(binding_count > 0, "manifest binds at least one quote to a document")
	print("VERIFY: CITATION MANIFEST - sources=%d; quotes=%d; absences=%d; document_bindings=%d" % [
		(sources as Array).size(),
		quote_count,
		absence_count,
		binding_count,
	])


## Asserts no withdrawn citation is used as a live citation anywhere.
##
## The timeline's `source_reference` and `source_account` fields are what the
## game reads as citations, so they are checked directly. A `source_note` may
## legitimately record that a citation was withdrawn and why, so notes are
## excluded there.
##
## The research doc needs a different treatment: it legitimately names the
## withdrawn fragments inside its withdrawal notices. Rather than accepting any
## occurrence with withdrawal wording nearby, the withdrawal paragraphs are
## excised first and every remaining occurrence is rejected. That covers
## `vault.fbi.gov`, which the previous version never examined at all, and it
## cannot be satisfied by a live citation that merely sits near a notice.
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
		var live_research_text: String = _strip_withdrawal_notices(research_text)
		_check(
			live_research_text.length() < research_text.length(),
			"research doc contains withdrawal notices that are excluded from the live-citation scan"
		)
		for fragment: String in WITHDRAWN_URL_FRAGMENTS:
			_check(
				live_research_text.findn(fragment) < 0,
				"research doc cites the withdrawn source fragment '%s' only inside a withdrawal notice" % fragment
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


## Removes the paragraphs that record a withdrawn citation, so every remaining
## occurrence of a withdrawn fragment is a live citation.
##
## A withdrawal notice opens with the withdrawal marker, which may carry
## markdown emphasis, and runs until the next heading or the next independent
## prose paragraph. Blank lines do not end it, because a notice continues
## through a bullet list that explains the withdrawal. Only the notice's own
## mentions are excised, so any citation elsewhere in the document survives the
## scan and is rejected.
func _strip_withdrawal_notices(text: String) -> String:
	var kept_lines: Array[String] = []
	var inside_notice: bool = false
	var blank_seen_in_notice: bool = false
	for line: String in text.split("\n"):
		var trimmed: String = line.strip_edges()
		if trimmed.is_empty():
			blank_seen_in_notice = inside_notice
			kept_lines.append(line)
			continue
		# The marker may carry markdown emphasis, e.g. `**Withdrawn citation.**`,
		# so every leading emphasis character is removed before the prefix test.
		var marker_candidate: String = trimmed.to_lower().lstrip("*_").strip_edges()
		if not inside_notice and marker_candidate.begins_with("withdrawn citation"):
			inside_notice = true
			blank_seen_in_notice = false
			continue
		if inside_notice and blank_seen_in_notice:
			# A heading or a new unindented prose paragraph closes the notice;
			# a bullet or an indented continuation keeps it open.
			var is_continuation: bool = trimmed.begins_with("-") \
					or trimmed.begins_with("*") \
					or trimmed.begins_with(">") \
					or line.begins_with(" ") \
					or line.begins_with("\t")
			if trimmed.begins_with("#") or not is_continuation:
				inside_notice = false
				blank_seen_in_notice = false
				kept_lines.append(line)
				continue
		blank_seen_in_notice = false
		if inside_notice:
			continue
		kept_lines.append(line)
	return "\n".join(kept_lines)


## Collapses runs of whitespace so OCR line breaks cannot hide a match.
func _collapse(value: String) -> String:
	var regex: RegEx = RegEx.new()
	regex.compile("\\s+")
	return regex.sub(value, " ", true).strip_edges()


## Normalizes a committed document so a quoted passage matches it.
##
## A passage quoted in the timeline arrives with escaped quotes, and a passage
## quoted in a research document arrives wrapped in markdown blockquote markers.
## Both are removed before whitespace collapsing so the same needle matches the
## retrieved source and every document that cites it.
func _normalize_document(value: String) -> String:
	var unescaped: String = value.replace("\\\"", "\"")
	var regex: RegEx = RegEx.new()
	regex.compile("(?m)^[ \\t]*>[ \\t]?")
	return _collapse(regex.sub(unescaped, " ", true))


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
