class_name StoryGraph
extends RefCounted
## Turns a StoryIndex into diagrams of the whole branching structure.
##   story_graph.html  open in any browser (renders with Mermaid)
##   story_graph.md    Mermaid block; renders on GitHub and in VS Code preview
##   story_graph.dot   Graphviz: dot -Tsvg story_graph.dot -o story_graph.svg
## Beats are boxes, fails are red, endings are green. Each arrow is one outcome,
## labelled with the choice, any conditions ("if ...") and effects ("sets ...").
## Beats are grouped by chapter; a thick "continue" arrow leads from an ending
## into the next chapter.

const DEFAULT_DIR := "res://docs/"
const MERMAID_URL := "https://cdn.jsdelivr.net/npm/mermaid@10.9.1/dist/mermaid.esm.min.mjs"


class Edge:
	var from: String
	var to: String
	var label: String
	var conditional: bool


## Writes all three files into dir. Returns the paths written.
static func export_all(index: StoryIndex, dir := DEFAULT_DIR) -> PackedStringArray:
	DirAccess.make_dir_recursive_absolute(dir)
	# Keeps Godot from importing anything in the docs folder.
	_write(dir.path_join(".gdignore"), "")
	var written: PackedStringArray = []
	var mermaid := to_mermaid(index)
	for pair in [
		["story_graph.dot", to_dot(index)],
		["story_graph.md", "# Story graph\n\n```mermaid\n%s```\n" % mermaid],
		["story_graph.html", _html(mermaid)],
	]:
		var path: String = dir.path_join(pair[0])
		if _write(path, pair[1]):
			written.append(path)
	return written


static func to_dot(index: StoryIndex) -> String:
	var lines: PackedStringArray = [
		"digraph Story {",
		"  rankdir=LR;",
		"  node [fontname=\"Helvetica\", fontsize=11];",
		"  edge [fontname=\"Helvetica\", fontsize=9];",
	]
	for group in _chapter_groups(index):
		var indent := "  "
		if group.chapter:
			lines.append("  subgraph cluster_%s {" % _safe_id(group.chapter.get_id()))
			lines.append("    label=%s; style=rounded; color=\"#999999\";" % _dot_str(group.chapter.heading()))
			indent = "    "
		for path: String in group.paths:
			var beat: Beat = index.beats[path]
			var style := ", penwidth=2" if path == index.start_path else ""
			lines.append("%s%s [shape=box, style=rounded%s, label=%s];"
					% [indent, _beat_node(beat), style, _dot_str(_beat_label(beat, path == index.start_path))])
		for entry: StoryIndex.Entry in group.entries:
			lines.append(indent + _dot_result(entry))
		if group.chapter:
			lines.append("  }")
	for edge in _edges(index):
		lines.append("  %s -> %s [label=%s%s];" % [edge.from, edge.to,
				_dot_str(edge.label.replace(" · ", "\n")), ", style=dashed" if edge.conditional else ""])
	for pair in _continue_edges(index):
		lines.append("  %s -> %s [label=\"continue\", penwidth=3];" % pair)
	lines.append("}")
	return "\n".join(lines) + "\n"


static func to_mermaid(index: StoryIndex) -> String:
	var lines: PackedStringArray = ["flowchart LR"]
	for group in _chapter_groups(index):
		var indent := "  "
		if group.chapter:
			lines.append("  subgraph %s [\"%s\"]" % [_safe_id(group.chapter.get_id()), _mm(group.chapter.heading())])
			indent = "    "
		for path: String in group.paths:
			var beat: Beat = index.beats[path]
			lines.append("%s%s[\"%s\"]" % [indent, _beat_node(beat), _mm(_beat_label(beat, path == index.start_path))])
		for entry: StoryIndex.Entry in group.entries:
			var shape := "([\"%s\"])" if entry.kind == Outcome.Kind.FAIL else "{{\"%s\"}}"
			lines.append("%s%s%s:::%s" % [indent, _result_node(entry.id), shape % _mm(_result_label(entry)),
					"fail" if entry.kind == Outcome.Kind.FAIL else "ending"])
		if group.chapter:
			lines.append("  end")
	for edge in _edges(index):
		lines.append("  %s %s|\"%s\"| %s" % [edge.from, "-.->" if edge.conditional else "-->",
				_mm(edge.label), edge.to])
	for pair in _continue_edges(index):
		lines.append("  %s ==>|continue| %s" % pair)
	lines.append("  classDef fail fill:#f6c6c2,stroke:#b3261e,color:#3b0b08")
	lines.append("  classDef ending fill:#c5ecc9,stroke:#1e7b34,color:#0b2e14")
	return "\n".join(lines) + "\n"


static func _edges(index: StoryIndex) -> Array[Edge]:
	var out: Array[Edge] = []
	for path in index.beat_paths:
		var beat: Beat = index.beats[path]
		for choice in beat.choices:
			if choice == null:
				continue
			var earlier_conditional := false
			for outcome in choice.outcomes:
				if outcome == null:
					continue
				var is_fallback := earlier_conditional and outcome.condition.strip_edges().is_empty()
				earlier_conditional = earlier_conditional or not outcome.condition.strip_edges().is_empty()
				var to := ""
				if outcome.kind == Outcome.Kind.NEXT:
					var next := StoryIndex.normalize_path(outcome.next_beat)
					if not index.beats.has(next):
						continue
					to = _beat_node(index.beats[next])
				elif outcome.result_id != &"":
					to = _result_node(String(outcome.result_id))
				else:
					continue
				var parts: PackedStringArray = [choice.label]
				var conditions: PackedStringArray = []
				for c in [choice.condition, outcome.condition]:
					if not c.strip_edges().is_empty():
						conditions.append(c.strip_edges())
				if not conditions.is_empty():
					parts.append("if " + " and ".join(conditions))
				if is_fallback:
					parts.append("otherwise")
				if not outcome.effects.is_empty():
					var effects: PackedStringArray = []
					for key in outcome.effects:
						effects.append("%s=%s" % [key, outcome.effects[key]])
					parts.append("sets " + ", ".join(effects))
				var edge := Edge.new()
				edge.from = _beat_node(beat)
				edge.to = to
				edge.label = " · ".join(parts)
				edge.conditional = not conditions.is_empty()
				out.append(edge)
	return out


## Beats and the fails/endings that happen in them, grouped by chapter in story
## order (so each chapter's box surrounds everything in it). Anything without a
## chapter comes last, ungrouped.
static func _chapter_groups(index: StoryIndex) -> Array[Dictionary]:
	var groups: Array[Dictionary] = []
	for chapter in index.chapters:
		groups.append({"chapter": chapter, "paths": [], "entries": []})
	var loose := {"chapter": null, "paths": [], "entries": []}
	for path in index.beat_paths:
		_group_for(groups, loose, index.chapter_of(path)).paths.append(path)
	for entry in index.entries:
		_group_for(groups, loose, entry.chapter).entries.append(entry)
	if not loose.paths.is_empty() or not loose.entries.is_empty():
		groups.append(loose)
	return groups


static func _group_for(groups: Array[Dictionary], loose: Dictionary, chapter: Chapter) -> Dictionary:
	for g in groups:
		if g.chapter == chapter:
			return g
	return loose


static func _dot_result(entry: StoryIndex.Entry) -> String:
	var is_fail := entry.kind == Outcome.Kind.FAIL
	return "%s [shape=%s, style=filled, fillcolor=\"%s\", label=%s];" % [
		_result_node(entry.id), "octagon" if is_fail else "doubleoctagon",
		"#f6c6c2" if is_fail else "#c5ecc9", _dot_str(_result_label(entry))]


## [from result node, to beat node] for every ending that continues on.
static func _continue_edges(index: StoryIndex) -> Array:
	var out := []
	for entry in index.entries:
		if not entry.next_beat.is_empty() and index.beats.has(entry.next_beat):
			out.append([_result_node(entry.id), _beat_node(index.beats[entry.next_beat])])
	return out


static func _beat_label(beat: Beat, is_start: bool) -> String:
	var title := beat.title if not beat.title.is_empty() else beat.get_id()
	return ("START: " if is_start else "") + title


static func _result_label(entry: StoryIndex.Entry) -> String:
	return ("FAIL: " if entry.kind == Outcome.Kind.FAIL else "ENDING: ") + entry.title


static func _beat_node(beat: Beat) -> String:
	return "beat_" + _safe_id(beat.get_id())


static func _result_node(id: String) -> String:
	return "result_" + _safe_id(id)


static func _safe_id(s: String) -> String:
	var out := ""
	for ch in s:
		out += ch if (ch.is_valid_identifier() or ch.is_valid_int()) else "_"
	return out


static func _dot_str(s: String) -> String:
	return "\"%s\"" % s.replace("\\", "\\\\").replace("\"", "\\\"").replace("\n", "\\n")


## Mermaid entity escapes, so quotes and < > survive inside labels and HTML.
static func _mm(s: String) -> String:
	return s.replace("\"", "#quot;").replace("<", "#lt;").replace(">", "#gt;").replace("&", "#amp;")


static func _html(mermaid: String) -> String:
	return """<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Story graph</title>
<style>
  body { font-family: system-ui, sans-serif; margin: 24px; background: #fafafa; color: #222; }
  p { color: #555; }
  /* The panel grows to the diagram's full width and the page scrolls, so the
     panel, chapter boxes and diagram all move together. */
  .mermaid { display: inline-block; min-width: 100%%; box-sizing: border-box; margin: 0;
             background: #fff; padding: 16px; border: 1px solid #ddd; border-radius: 8px; }
</style>
</head>
<body>
<h1>Story graph</h1>
<p>Boxes are beats (grouped by chapter), red is a fail, green is an ending. Dashed arrows only happen when their condition is true; thick arrows continue into the next chapter.
Regenerate with tools/export_story_graph.gd.</p>
<pre class="mermaid">
%s</pre>
<script type="module">
  import mermaid from "%s";
  mermaid.initialize({ startOnLoad: true, flowchart: { useMaxWidth: false } });
</script>
</body>
</html>
""" % [mermaid, MERMAID_URL]


static func _write(path: String, text: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Couldn't write %s: %s" % [path, error_string(FileAccess.get_open_error())])
		return false
	file.store_string(text)
	return true
