extends RefCounted
## Complete a verified sibling file before replacing an existing user artifact.
## Each caller owns its serialization and input budget; this boundary owns I/O.

static func write(path: String, encoded: PackedByteArray) -> Error:
	var absolute := ProjectSettings.globalize_path(path)
	# Keep the staging basename short: an otherwise valid 255-byte destination
	# must not become unwritable merely because a suffix exceeds that limit.
	var temporary := absolute.get_base_dir().path_join("xenovection.part-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if FileAccess.file_exists(temporary) or DirAccess.dir_exists_absolute(temporary):
		return ERR_ALREADY_EXISTS
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(encoded)
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		var written := FileAccess.get_file_as_bytes(temporary)
		if written != encoded: error = ERR_FILE_CORRUPT
	if error == OK:
		error = DirAccess.rename_absolute(temporary, absolute)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error
