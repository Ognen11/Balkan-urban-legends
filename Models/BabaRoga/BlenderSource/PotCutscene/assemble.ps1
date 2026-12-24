param([string]$mode = "stills", [string]$frames = "")
$here = $PSScriptRoot
$repo = (Resolve-Path "$here\..\..\..\..").Path
$B = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
$u = New-Object Text.UTF8Encoding $false
$old = [IO.File]::ReadAllText("$repo\tools\blender\pot_cutscene.py").Replace("`r`n", "`n")
if (Test-Path "$here\scripts\v1.py") { $old = [IO.File]::ReadAllText("$here\scripts\v1.py") } else { [IO.File]::WriteAllText("$here\scripts\v1.py", $old, $u) }
$head = $old.Substring(0, $old.IndexOf("# ---------------------------------------------------------------- choreography"))
$head = $head.Replace("# Baba Roga `"into the pot`" death cutscene.", "# Baba Roga tears the player apart and throws every piece into her pot.").Replace("python build_cutscene.py -- <repo> [render|stills|export|all]", "python pot_cutscene.py -- <repo> [stills|export|all] [frame,frame,...]")
$head = $head.Replace("END = 228`nCUT_B = 88      # hidden shelf camera`nCUT_C = 170     # ceiling camera over the pot`n", "END = 372`n").Replace("RIM = 1.39`n", "")
$head = $head.Replace('CARETAKER_BLEND = os.path.join(REPO, "Models", "Player", "BlenderSource", "PlayableCharacter.blend")', 'CARETAKER_GLB = os.path.join(REPO, "Models", "Player", "Caretaker.glb")')
$head = $head.Replace("FRAMES = list(range(0, END + 1, 2))`n`n`n", "")
$a = $head.IndexOf("with bpy.data.libraries.load(CARETAKER_BLEND"); $b2 = $head.IndexOf("vic.animation_data_clear()")
$new = @'
# The game's own player model, so the pieces match it exactly.
before = set(bpy.data.objects)
bpy.ops.import_scene.gltf(filepath=CARETAKER_GLB)
arrived = [o for o in bpy.data.objects if o not in before]
vic = next(o for o in arrived if o.type == 'ARMATURE')
vic.name = "Caretaker_Rig"
vic_meshes = [o for o in arrived if o.type == 'MESH' and o.parent == vic]
for o in [o for o in arrived if o.type == 'MESH' and o.parent != vic]:
    bpy.data.objects.remove(o)
CROWN = max(v.co.z for o in vic_meshes for v in o.data.vertices)

'@
$new = $new.Replace("`r`n", "`n")
$head = $head.Substring(0, $a) + $new + $head.Substring($b2)
$head = $head.Replace('VIC_REST_ROOT = VR["root"].head_local.copy() + vic_loc' + "`n", "")
$mid = [IO.File]::ReadAllText("$here\scripts\v2_mid.py").Replace("`r`n", "`n").Replace('VR["head"].tail_local.z + 0.015', 'CROWN + 0.005')
$tail = [IO.File]::ReadAllText("$here\scripts\v2_tail.py").Replace("`r`n", "`n")
[IO.File]::WriteAllText("$here\scripts\build_cutscene.py", $head + $mid.TrimEnd() + "`n`n`n" + $tail, $u)
Remove-Item "$here\renders\s_*" -ErrorAction SilentlyContinue
$list = @('-b', '--factory-startup', '--python', "$here\scripts\build_cutscene.py", '--', $repo, $mode); if ($frames) { $list += $frames }
& $B @list *> "$here\build.log"
Select-String -Path "$here\build.log" -Pattern 'Error|Traceback|BUILD OK|DONE|, line \d+|^INFO_' | Select-Object -Last 45 | % Line
if ($mode -ne "export") {
  Add-Type -AssemblyName System.Drawing
  $d = "$here\renders"; $f = @(Get-ChildItem "$d\s_*.jpg" | Sort-Object Name); $cols = 5; $rows = [math]::Ceiling($f.Count / $cols)
  if ($f.Count) {
    $b = New-Object Drawing.Bitmap (480 * $cols), (270 * $rows); $g = [Drawing.Graphics]::FromImage($b); $font = New-Object Drawing.Font 'Arial', 14; $i = 0
    foreach ($x in $f) { $im = [Drawing.Image]::FromFile($x.FullName); $px = 480 * ($i % $cols); $py = 270 * [math]::Floor($i / $cols); $g.DrawImage($im, $px, $py, 480, 270); $g.DrawString($x.BaseName, $font, [Drawing.Brushes]::Yellow, $px + 5, $py + 5); $im.Dispose(); $i++ }
    $b.Save("$d\sheet.jpg", [Drawing.Imaging.ImageFormat]::Jpeg)
  }
}
"ASSEMBLE DONE"
