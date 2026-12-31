extends Node2D

# 把一投的結算演出合成成一條 WAV（節奏與音色跟遊戲內同一份程式：tally_plan.gd、tally_sfx.gd）
#   godot --headless --path . res://tests/tally_wav.tscn -- mul=2 tier=1 out=shots/x.wav

const TSfx = preload("res://scripts/v4/tally_sfx.gd")
const TPlan = preload("res://scripts/v4/tally_plan.gd")


func _ready() -> void:
	var mul := 2.0
	var tier := 1
	var out := "user://tally.wav"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("mul="):
			mul = float(a.substr(4))
		elif a.begins_with("tier="):
			tier = int(a.substr(5))
		elif a.begins_with("out="):
			out = a.substr(4)
	var q := {"raw": 200.0, "base": 15.0, "extra": 40.0, "ball_mult": 1.0, "pmul": mul, "settle_mul": 1.0,
		"split_mul": 1.0, "carry_mul": 1.0, "pocket": {"id": "whale"}}
	var steps: Array = TPlan.build([q], func(h: float) -> float: return roundf(h * 10.0), roundf(255.0 * mul * 10.0), tier)
	var events: Array = []
	var t := 0.0
	for st in steps:
		match String(st["k"]):
			"hold":
				events.append({"t": t, "tone": "land"})
			"add":
				events.append({"t": t, "tone": "land"})
			"mul":
				events.append({"t": t, "tone": "mult" if mul > 1.0 else "cut", "pitch": clampf(mul, 0.9, 1.6) * 0.8})
			"total":
				events.append({"t": t, "tone": "slam"})
				events.append({"t": t, "tone": "big"})
		print("STEP %-7s t=%.2f sec=%.2f → %d" % [st["k"], t, float(st["sec"]), int(st["to"])])
		t += float(st["sec"])
	TSfx.render_preview(out, events)
	print("WAV %s" % out)
	get_tree().quit()
