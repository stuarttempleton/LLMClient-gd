# 
# THIS IS A HELPER TO WORKAROUND GODOT'S INPUT QUIRKS FOR SHIFT-ENTER 
# EVENT PROPAGATION.
#
extends TextEdit

signal submitted()

func _gui_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER or e.physical_keycode == KEY_ENTER:
			if e.shift_pressed:
				# Manually insert a newline at the caret.
				# Using a complex op keeps caret/indexing sane.
				begin_complex_operation()
				insert_text_at_caret("\n")
				end_complex_operation()
				accept_event()
			else:
				# Consume Enter, but signal to chat handler.
				accept_event()
				call_deferred("_emit_submit")

func _emit_submit() -> void:
	submitted.emit()
