param([string]$fix = "", [switch]$import, [string]$frames = "20,50,66,73,76,82,97,110,117,120,126,139,152,159,163,172,188,201,205,214,226,240,245,249,256,262,281,292,302,316,340,356", [int]$cols = 4, [int]$w = 480)
$here = $PSScriptRoot
$wt = (Resolve-Path "$here\..\..\..\..\.claude\worktrees\pot-cutscene").Path
$G = "C:\Users\ognje\Desktop\Godot_v4.7.2-stable_win64.exe"; $B = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
Set-Location $wt
if ($fix) { & $B -b --factory-startup --python "$here\$fix" *> "$here\patch.log"; Select-String "$here\patch.log" -Pattern '^patched|Error' | % Line; if (-not (Select-String "$here\patch.log" -Pattern '^patched' -Quiet)) { "FIX FAILED"; exit } }
if ($import) { $p = Start-Process $G -ArgumentList '--headless', '--path', '.', '--import' -PassThru -RedirectStandardOutput $env:TEMP\imp.log -RedirectStandardError $env:TEMP\imp.err; $null = $p.WaitForExit(500000); Select-String $env:TEMP\imp.err -Pattern 'SCRIPT ERROR|Parse Error|SHADER' -Context 0, 2 | select -First 6 | Out-String }
$s = @'
extends Node

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var tree := get_tree()
	tree.root.get_node("AdventureInventory")._checkpoint_store.directory = "user://pot_stills"
	get_parent().remove_child(self)
	tree.root.add_child(self)
	tree.change_scene_to_file("res://baba_roga.tscn")
	await tree.scene_changed
	for i in 700: await tree.physics_frame
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(960, 540)
	var player = tree.get_first_node_in_group("player")
	var witch = tree.get_first_node_in_group("baba_roga")
	witch.activity_timer.stop()
	witch.set_physics_process(true)
	witch.global_position = player.global_position - Vector3.UP + Vector3(0.9, 0.0, 0.0)
	witch.target = player
	witch._begin_drag()
	await tree.physics_frame
	player.struggle_time = player.struggle_limit
	await tree.physics_frame
	await tree.physics_frame
	var c = player.pot_cutscene
	witch.set_physics_process(false)
	c.set_process(false)
	var ap: AnimationPlayer = c.find_children("*", "AnimationPlayer", true, false)[0]
	ap.pause()
	print("ANIMS ", ap.get_animation_list(), " bones ", c.gore.body.get_bone_name(5))
	var wanted := "FRAMES".split(",")
	for f in range(0, 372):
		ap.seek(f / 24.0, true)
		c.elapsed = f / 24.0 - 1.0 / 24.0
		c._process(1.0 / 24.0)
		await tree.process_frame
		c.cauldron.spoon.hide()
		if str(f) in wanted:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("OUT/g_%03d.jpg" % f, 0.92)
	print("STILLS OK")
	tree.quit()
'@
[IO.File]::WriteAllText("$wt\stills_tmp.gd", $s.Replace("`r`n", "`n").Replace("FRAMES", $frames).Replace("OUT/", ($here.Replace("\", "/") + "/renders/")))
[IO.File]::WriteAllText("$wt\stills_tmp.tscn", "[gd_scene format=3]`n`n[ext_resource type=`"Script`" path=`"res://stills_tmp.gd`" id=`"1`"]`n`n[node name=`"S`" type=`"Node`"]`nscript = ExtResource(`"1`")`n")
Remove-Item "$here\renders\g_*.jpg" -ErrorAction SilentlyContinue
$p = Start-Process $G -ArgumentList '--path', '.', '--windowed', '--resolution', '960x540', '--fixed-fps', '24', 'res://stills_tmp.tscn' -PassThru -RedirectStandardOutput $env:TEMP\s.log -RedirectStandardError $env:TEMP\s.err
if (-not $p.WaitForExit(240000)) { $p.Kill(); "timeout" }
Select-String $env:TEMP\s.log -Pattern 'ANIMS|STILLS' | % Line
Select-String $env:TEMP\s.err -Pattern 'SCRIPT ERROR|SHADER|Parse Error|Node not found' -Context 0, 3 | select -First 6 | Out-String -Width 200
Remove-Item "$wt\stills_tmp.*"
powershell -ExecutionPolicy Bypass -File "$here\big.ps1" 'g_*.jpg' $cols $w
"SHOTS DONE"
