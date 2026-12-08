extends RefCounted
## Complete a verified sibling file before replacing an existing user artifact.
## Each caller owns its serialization and input budget; this boundary owns I/O.

static func write(path: String, encoded: PackedByteArray, keep_backup: bool = false) -> Error:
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
		var reader := FileAccess.open(temporary, FileAccess.READ)
		if reader == null:
			error = FileAccess.get_open_error()
		elif reader.get_length() != encoded.size():
			error = ERR_FILE_CORRUPT
		else:
			var written := reader.get_buffer(encoded.size())
			error = reader.get_error()
			if error == OK and written != encoded: error = ERR_FILE_CORRUPT
		if reader != null: reader.close()
	# Rotate an existing save only after the complete new bytes are verified.
	# Renaming onto an existing backup keeps the prior backup until rotation
	# succeeds. The two filenames are not a crash-atomic transaction.
	var backup := absolute + ".bak"
	var rotated := false
	if error == OK and keep_backup and FileAccess.file_exists(absolute):
		error = DirAccess.rename_absolute(absolute, backup)
		rotated = error == OK
	if error == OK:
		error = DirAccess.rename_absolute(temporary, absolute)
		if error != OK and rotated:
			# If rollback itself is refused, the preceding save stays at .bak.
			DirAccess.rename_absolute(backup, absolute)
	if error != OK:
		DirAccess.remove_absolute(temporary)
	return error
