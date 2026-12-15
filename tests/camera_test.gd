# Copyright (C) 2026 Artur-Fedjukevits
# Author: Artur-Fedjukevits
# SPDX-License-Identifier: GPL-3.0-or-later

## Camera window test: needs a stream, e.g.
##   python3 tests/mock_camera_ws.py
## then: godot --headless --path . -s res://tests/camera_test.gd [-- 127.0.0.1]
extends SceneTree

var fails := 0


func check(cond: bool, msg: String) -> void:
	print(("  OK   " if cond else "  FAIL ") + msg)
	if not cond:
		fails += 1


func _initialize() -> void:
	var host := "127.0.0.1"
	var ua := OS.get_cmdline_user_args()
	if ua.size() > 0:
		host = ua[0]
	check(CameraView.make_url("192.168.10.202") == "ws://192.168.10.202:9091", "URL from IP")
	check(CameraView.make_url("ws://192.168.10.202:9090") == "ws://192.168.10.202:9091", "URL from rosbridge address")
	check(CameraView.make_url("192.168.10.202", 9091, "eye_left") == "ws://192.168.10.202:9091/eye_left", "URL with a camera path")
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	await create_timer(0.5).timeout
	var cv: CameraView = main.camera_view
	check(cv != null and cv.visible, "camera window created")
	cv.connect_to(host)
	await create_timer(4.0).timeout
	print("  frames %d, dropped %d, errors %d, size %s" % [cv.frames, cv.dropped, cv.bad, cv.last_frame_size])
	check(cv.frames >= 40, "frames arrive (~15 fps, ≥ 40 in 4 s)")
	check(cv.last_frame_size == Vector2i(640, 480), "frame 640×480")
	check(cv.bad == 0, "all frames decoded")
	check(cv.is_streaming(), "stream active")
	cv.disconnect_stream()
	await create_timer(0.5).timeout
	var n := cv.frames
	await create_timer(1.0).timeout
	check(cv.frames == n, "no frames after disconnect")

	# eye window: off at startup, its own stream, L/R switch, both windows on screen and not overlapping
	var ev: CameraView = main.eye_view
	check(not ev.visible and ev.url == "", "eye window hidden and not connected at startup")
	main._robot_host = host
	main._url.text = "192.0.2.1"                # edited after “Connect”: must not be used
	main._conn_btn.text = "Disconnect"          # as after “Connect”, without rosbridge
	main._cam_toggle.button_pressed = false
	main._cam_toggle.button_pressed = true
	main._eye_toggle.button_pressed = true
	await create_timer(3.0).timeout
	check(ev.visible and ev.url.ends_with("/eye_left"), "eye window shows the left eye first: " + ev.url)
	check(ev.frames >= 20 and ev.last_frame_size == Vector2i(1280, 960), "eye frames arrive: %d, %s" % [ev.frames, ev.last_frame_size])
	check(cv.is_streaming() and cv.last_frame_size == Vector2i(640, 480), "OAK-D streams at the same time")
	root.size = Vector2i(1280, 720)             # a phone's height
	await process_frame
	check(is_equal_approx(root.get_visible_rect().size.y, 720.0), "viewport 720 high: %s" % root.get_visible_rect().size)
	for large: CameraView in [null, cv, ev]:
		if large != null:
			large.set_large(true)
			main._on_camera_size(large)
		await process_frame
		var a := cv.get_global_rect()
		var b := ev.get_global_rect()
		var vp := root.get_visible_rect()
		check(not a.intersects(b) and vp.encloses(a) and vp.encloses(b), "layout: %s %s" % [a, b])
		if large != null:
			check(large.size.x > (ev if large == cv else cv).size.x, "the tapped window is the large one")
	check(ev._view.texture != null, "left eye picture shown")
	ev.set_source(1)
	check(ev._view.texture == null, "switching the eye clears the old picture")
	await create_timer(2.0).timeout
	check(ev.url.ends_with("/eye_right") and ev.is_streaming(), "switched to the right eye")
	main._eye_toggle.button_pressed = false
	await create_timer(0.5).timeout
	n = ev.frames
	await create_timer(1.0).timeout
	check(not ev.visible and ev.frames == n, "hidden eye window: stream off")
	print("RESULT: %s (%d fails)" % ["PASS" if fails == 0 else "FAIL", fails])
	quit(fails)
