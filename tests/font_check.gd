extends Node2D

# 字型檢查：把幾個字直接畫出來，看是否有字回退成系統字（筆畫變細）
func _ready() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(720, 300)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var ci := ColorRect.new()
	ci.size = Vector2(720, 300)
	ci.color = Color("#f6f4fb")
	vp.add_child(ci)
	var lab := Label.new()
	lab.position = Vector2(20, 20)
	lab.add_theme_font_override("font", load("res://assets/ui_font.otf"))
	lab.add_theme_font_size_override("font_size", 28)
	lab.add_theme_color_override("font_color", Color("#17142b"))
	lab.text = "撿 刷 新 商 金 幣 彈 珠 撿到 刷新商品\n金幣商店 前往第 2 關 收工・全台制霸\n按住看詳情 刪 匯 叮咚 噗 眨 輻 餵 鬥 踏躲趟\n衝勁 鎖定 門檻 還原 －＋"
	vp.add_child(lab)
	for i in 4:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png("res://shots/font_check.png")
	print("saved font_check")
	get_tree().quit()
