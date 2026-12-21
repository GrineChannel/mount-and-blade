extends RefCounted
## Small, bounded JSON files; write to a sibling and verify before replacing.
const MAX_BYTES := 512*1024

static func read_text(path: String) -> String:
	var file := FileAccess.open(path,FileAccess.READ)
	if file==null: return ""
	if file.get_length()<=0 or file.get_length()>MAX_BYTES:
		file.close()
		return ""
	var text := file.get_as_text()
	file.close()
	return text

static func parse(text: String) -> Variant:
	if text.is_empty(): return null
	var parser:=JSON.new()
	if parser.parse(text)!=OK: return null
	return parser.data

static func prepare(path: String, text: String) -> bool:
	if text.is_empty() or text.to_utf8_buffer().size()>MAX_BYTES: return false
	var file:=FileAccess.open(path+".tmp",FileAccess.WRITE)
	if file==null: return false
	file.store_string(text)
	file.flush()
	var error:=file.get_error()
	file.close()
	if error!=OK or read_text(path+".tmp")!=text:
		DirAccess.remove_absolute(path+".tmp")
		return false
	return true

static func commit_prepared(path: String) -> bool:
	if DirAccess.rename_absolute(path+".tmp",path)==OK: return true
	DirAccess.remove_absolute(path+".tmp")
	return false

static func atomic_text(path: String, text: String) -> bool:
	return prepare(path,text) and commit_prepared(path)
