extends RefCounted

# v7.2 結算音效：全部程序合成（不新增任何音檔，Web 匯出也不會變肥）
#   - 落地「咚」、倍率「鏘」、總分爆開「噹——」各有自己的音色
#   - 沒進站扣分「咻嗚」往下滑；折扣倍率是悶的「噗」；總分蓋章是重低音；突破線有長一點的號角
#   - 什麼時候播由節奏表 tally_plan.gd 決定

const RATE := 22050            # 取樣率（mono、16-bit；檔案小、Web 也吃得動）

# ============================ 合成 ============================
static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		var v := clampf(samples[i], -1.0, 1.0)
		data.encode_s16(i * 2, int(round(v * 32000.0)))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


# 低頻「咚」：正弦下滑＋一點沙沙
static func _thud(freq: float, dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		var f := freq * (1.0 - 0.55 * clampf(t / dur, 0.0, 1.0))
		ph += TAU * f / RATE
		var env := pow(2.718281828, -9.0 * t)
		var s := sin(ph) * env
		# 極短噪音（用不規則相位近似），只留 30ms
		if t < 0.03:
			s += 0.25 * sin(ph * 7.3 + 1.7) * (1.0 - t / 0.03)
		out[i] = s * 0.60
	return out


# 倍率「厚實收尾」：低音三和音（C3-G3-C4-G4-C5）＋一點金屬泛音，低頻撐得住
static func _thick(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var notes := [130.81, 196.0, 261.63, 392.0, 523.25]
	var atk := maxi(1, int(0.006 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var env := pow(2.718281828, -3.4 * t)
		if i < atk:
			env *= float(i) / float(atk)
		var s := 0.0
		for k in notes.size():
			var w := 0.34
			var dcy := 1.0
			if k > 0:
				w = 0.22 / float(k)
				dcy = 1.0 + 1.3 * float(k)
			s += sin(TAU * float(notes[k]) * t) * pow(2.718281828, -dcy * t) * w
		s += 0.12 * sin(TAU * 1046.5 * t) * pow(2.718281828, -8.0 * t)
		out[i] = s * env * 0.58
	return out


# 總分爆開：大三和弦往上掃，尾音長
static func _fanfare(dur: float, notes := [523.25, 659.25, 783.99, 1046.5], step := 0.045,
		decay := 4.2) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var atk := maxi(1, int(0.005 * RATE))
	for i in n:
		var t := float(i) / float(RATE)
		var env := pow(2.718281828, -decay * t)
		if i < atk:
			env *= float(i) / float(atk)
		var s := 0.0
		for k in notes.size():
			var t0 := step * float(k)          # 各音依序進來（琶音）
			if t < t0:
				continue
			var tt := t - t0
			s += sin(TAU * float(notes[k]) * tt) * pow(2.718281828, -2.0 * tt) * 0.30
		out[i] = s * env * 0.62
	return out


# 往下滑的一聲：沒進站扣分、折扣倍率
static func _slide(freq_a: float, freq_b: float, dur: float, decay: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		ph += TAU * lerpf(freq_a, freq_b, sqrt(t / dur)) / RATE
		var env := exp(-decay * t) * minf(1.0, float(i) / 90.0) * minf(1.0, float(n - i) / 200.0)
		out[i] = (sin(ph) + 0.30 * sin(ph * 2.0) + 0.18 * sin(ph * 3.0)) * env * 0.42
	return out


# 撞擊：低頻往下掉＋很短的雜音，尾巴比落地長
static func _slam(dur: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	for i in n:
		var t := float(i) / float(RATE)
		ph += TAU * (55.0 + 110.0 * exp(-14.0 * t)) / RATE
		var s := sin(ph) * exp(-5.0 * t) + 0.35 * sin(ph * 2.0) * exp(-9.0 * t)
		if t < 0.05:
			s += 0.4 * sin(ph * 11.7 + 40.0 * sin(ph * 5.3)) * (1.0 - t / 0.05)
		out[i] = clampf(s * minf(1.0, float(i) / 40.0), -1.0, 1.0) * 0.80
	return out


static func loss_stream() -> AudioStreamWAV:
	return _wav(_slide(520.0, 130.0, 0.42, 3.5))


static func cut_stream() -> AudioStreamWAV:
	return _wav(_slide(260.0, 120.0, 0.24, 9.0))


static func slam_stream() -> AudioStreamWAV:
	return _wav(_slam(0.55))


static func win_stream() -> AudioStreamWAV:
	return _wav(_fanfare(1.0, [523.25, 659.25, 783.99, 1046.5, 1318.5], 0.075, 2.2))


static func land_stream() -> AudioStreamWAV:
	return _wav(_thud(240.0, 0.26))


static func mult_stream() -> AudioStreamWAV:
	return _wav(_thick(0.55))


static func big_stream() -> AudioStreamWAV:
	return _wav(_fanfare(0.62))


# ============================ 離線試聽 ============================
# 把同一組排程合成成一條 WAV（試聽用；音色與遊戲內完全相同，只是直接算好時間軸）
static func render_preview(path: String, events: Array) -> void:
	# events: [{t: 秒, tone: "land"/"mult"/"cut"/"slam"/"big", pitch: float}]
	var total_t := 0.0
	for e in events:
		total_t = maxf(total_t, float(e.get("t", 0.0)))
	var n := int((total_t + 1.2) * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for e in events:
		var start := int(float(e.get("t", 0.0)) * RATE)
		var pitch := float(e.get("pitch", 1.0))
		var tone := String(e["tone"])
		var seg: PackedFloat32Array
		match tone:
			"land":
				seg = _thud(240.0, 0.26)
			"mult":
				seg = _thick(0.55 / pitch)
			"cut":
				seg = _slide(260.0, 120.0, 0.24, 9.0)
			"slam":
				seg = _slam(0.55)
			"big":
				seg = _fanfare(0.62)
		for i in seg.size():
			var j := start + i
			if j >= 0 and j < n:
				buf[j] += seg[i]
	# 正規化到 0.9，寫成 16-bit WAV
	var peak := 0.0001
	for v in buf:
		peak = maxf(peak, absf(v))
	var g := 0.9 / peak
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(round(clampf(buf[i] * g, -1.0, 1.0) * 32000.0)))
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_buffer("RIFF".to_ascii_buffer())
	var sz := PackedByteArray()
	sz.resize(4)
	sz.encode_u32(0, 36 + data.size())
	f.store_buffer(sz)
	f.store_buffer("WAVEfmt ".to_ascii_buffer())
	var fsz := PackedByteArray()
	fsz.resize(4)
	fsz.encode_u32(0, 16)              # fmt chunk 大小（少了這個，解碼器會把取樣率讀成格式）
	f.store_buffer(fsz)
	var fmt := PackedByteArray()
	fmt.resize(16)
	fmt.encode_u16(0, 1)              # PCM
	fmt.encode_u16(2, 1)              # mono
	fmt.encode_u32(4, RATE)
	fmt.encode_u32(8, RATE * 2)       # byte rate
	fmt.encode_u16(12, 2)             # block align
	fmt.encode_u16(14, 16)            # bits
	f.store_buffer(fmt)
	f.store_buffer("data".to_ascii_buffer())
	var dsz := PackedByteArray()
	dsz.resize(4)
	dsz.encode_u32(0, data.size())
	f.store_buffer(dsz)
	f.store_buffer(data)
	f.close()
