extends SceneTree
## #90 review captures: the room with Build, the palette's goods and floors with
## prices, a selected piece with Turn and Sell, and a selected seated guest.
##   python3 tools/test_native.py --script tests/capture_build_palette.gd --visible --resolution 390x844 --output review/90/phone
const Session = preload("res://scripts/session.gd")
var app
var destination := ""

func _initialize() -> void: call_deferred("run")

func settle(seconds: float) -> void:
	var end := Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		app._refresh(); await process_frame

func capture(name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(destination.path_join(name + ".png"))
	print("captured " + name)

func run() -> void:
	destination = OS.get_environment("SUSHI_LOOP_CAPTURE_OUTPUT")
	DirAccess.make_dir_recursive_absolute(destination)
	app = load("res://main.tscn").instantiate()
	app.simulation_enabled = false
	root.add_child(app)
	await process_frame
	if app.performance_overlay != null: app.performance_overlay.hide()
	app.session = Session.new_room_session(90)
	for i in 160: app.session.advance(0.25)
	app._refresh(); app._layout()
	app._open_grid()
	app.grid_screen.enter_room_requested.emit("2,3")
	await settle(1.0)
	await capture("01-room-build")
	app._editor_command({"type": "set_mode", "mode": "edit"})
	await settle(0.5)
	await capture("02-palette-goods")
	app.session.command({"type": "editor_place", "inventory_id": "plant-angular", "x": 3, "y": 6})
	var plant := ""
	for o in app.session.snapshot().objects:
		if o.get("art_id") == "plant-angular": plant = o.id
	app._editor_command({"type": "editor_select", "id": plant})
	await settle(0.5)
	await capture("03-selected-turn-sell")
	app._editor_command({"type": "editor_select", "id": null})
	app._editor_command({"type": "editor_layer", "layer": "floor"})
	app._floor_select("jade")
	app.session.command({"type": "floor_paint", "cells": [{"x": 0, "y": 8}, {"x": 1, "y": 8}, {"x": 2, "y": 8}, {"x": 0, "y": 7}]})
	await settle(0.5)
	await capture("04-palette-floors")
	app._floor_select("")
	app._editor_command({"type": "set_mode", "mode": "live"})
	for g in app.session.snapshot().customers:
		if g.phase in ["waiting", "eating"]:
			app._editor_command({"type": "editor_select", "id": g.id}); break
	await settle(0.5)
	await capture("05-guest-selected-hidden")
	quit()
