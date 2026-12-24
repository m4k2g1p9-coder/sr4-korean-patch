# Builds the Korean patch files from YOUR installed copy of Saints Row IV (Re-Elected, Steam) into -PatchDir.
# Nothing from the game is shipped with this repository; fonts, string tables and voice banks are read from the game.
param([Parameter(Mandatory = $true)][string]$Game, [Parameter(Mandatory = $true)][string]$PatchDir,
  [string]$Translation = "$PSScriptRoot\..\translation", [float]$Em = 26, [float]$Dx = 0.5, [float]$Dy = -2.1)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
if (-not ('LeStrings' -as [type])) { Add-Type -Path "$PSScriptRoot\SrPack.cs", "$PSScriptRoot\SrFont.cs", "$PSScriptRoot\KoPatch.cs", "$PSScriptRoot\SrBank.cs" -ReferencedAssemblies System.Drawing }
$CACHE = "$Game\packfiles\pc\cache"
$DST = (Resolve-Path $Translation).Path
$Utf8 = New-Object System.Text.UTF8Encoding($false)
function Read-Lines([string]$path) { return [System.IO.File]::ReadAllLines($path, $Utf8) }
function Test-DataRow([string]$line) { return $line.StartsWith('| `') }
function Split-Row([string]$line) {
  $p = $line.Split('|')
  if ($p.Count -ne 6) { throw "Bad pipe count ($($p.Count)): $line" }
  $c = @()
  for ($k = 1; $k -le 4; $k++) { $s = $p[$k]; if ($s.StartsWith(' ')) { $s = $s.Substring(1) }; if ($s.EndsWith(' ')) { $s = $s.Substring(0, $s.Length - 1) }; $c += , $s }
  return , $c
}
if (Test-Path -LiteralPath $PatchDir) { Remove-Item -LiteralPath $PatchDir -Recurse -Force }
New-Item -ItemType Directory $PatchDir | Out-Null
$misc = [SrPack]::Open("$CACHE\misc.vpp_pc")
function Get-Entry([string]$n) { [byte[]]$b = $misc.Read($misc.Find($n)); return , $b }
$usMap = [CharMap]::new([Text.Encoding]::ASCII.GetString((Get-Entry 'charlist_us.dat')))
$skMap = [CharMap]::new([Text.Encoding]::ASCII.GetString((Get-Entry 'charlist_sk.dat')))

function ConvertFrom-Cell([string]$s) {
  $s = $s.Replace('<br>', "`n")
  $s = [regex]::Replace($s, '&#(\d+);', { param($m) [string][char][int]$m.Groups[1].Value })
  return $s.Replace('&lt;', '<').Replace('&gt;', '>').Replace('&quot;', '"').Replace('&amp;', '&')
}

# 1) Korean rows from 교정본 string tables
$ko = @{}
Get-ChildItem -LiteralPath (Join-Path $DST '01_영어_문자열표') -File -Filter *.md | Where-Object { $_.Name -notmatch '전체' } | ForEach-Object {
  foreach ($l in (Read-Lines $_.FullName)) {
    if (-not (Test-DataRow $l)) { continue }
    $c = Split-Row $l
    $m = [regex]::Match($c[0], '^`([a-z0-9_]+)/([0-9A-F]{8})`')
    if (-not $m.Success) { continue }
    $ko["$($m.Groups[1].Value)/$($m.Groups[2].Value)"] = @($c[1], $c[2])
  }
}
"korean rows loaded: $($ko.Count)"

# 2) decode game tables, pick Korean
$tables = [ordered]@{}; $stat = @{ ko = 0; kept = 0; enMismatch = 0 }
$missing = New-Object 'System.Collections.Generic.List[int]'
foreach ($e in ($misc.Entries | Where-Object { $_.Name -match '_us\.le_strings$' -and $_.Name -notmatch 'ggp|nx64' })) {
  $tname = $e.Name -replace '_us\.le_strings$', ''
  $t = [LeStrings]::new((Get-Entry $e.Name))
  $final = @{}
  foreach ($k in @($t.Text.Keys)) {
    $orig = $usMap.Decode($t.Text[$k])
    $id = "$tname/{0:X8}" -f $k
    $val = $orig
    if ($ko.ContainsKey($id) -and $ko[$id][1] -ne '' -and $ko[$id][0].Trim() -ne '') {
      $en = ConvertFrom-Cell $ko[$id][0]
      if ($en -ne ($orig -replace "`r`n", "`n" -replace "`r", "`n")) { $stat.enMismatch++ }
      $val = ConvertFrom-Cell $ko[$id][1]
      if ($orig.Contains("`r`n")) { $val = $val.Replace("`n", "`r`n") }
      $stat.ko++
    } else { $stat.kept++ }
    $final[$k] = $val
    [void]$skMap.Encode($val, $missing)
  }
  $tables[$tname] = @($t, $final)
}
"strings: korean=$($stat.ko) kept=$($stat.kept) enMismatch=$($stat.enMismatch)"
"missing glyphs: $($missing.Count)"

# 1b) voice-bank subtitle rows
$voice = @{}
Get-ChildItem -LiteralPath (Join-Path $DST '02_음성뱅크') -File -Filter *.md | Where-Object { $_.Name -notmatch '전체' } | ForEach-Object {
  foreach ($l in (Read-Lines $_.FullName)) {
    if (-not (Test-DataRow $l)) { continue }
    $c = Split-Row $l
    $m = [regex]::Match($c[0], '^`([^/`]+)/([^/`]+)/([0-9A-F]{8}/[0-9A-F]{8}/[0-9A-F]{8}/\d+)`')
    if (-not $m.Success -or $c[2].Trim() -eq '' -or $c[1].Trim() -eq '') { continue }
    $bk = ($m.Groups[1].Value + '/' + $m.Groups[2].Value).ToLower()
    if (-not $voice.ContainsKey($bk)) { $voice[$bk] = @{} }
    $v = ConvertFrom-Cell $c[2]
    $voice[$bk][$m.Groups[3].Value] = $v
    [void]$skMap.Encode($v, $missing)
  }
}
"voice banks with rows: $($voice.Count), rows: $(($voice.Values | ForEach-Object Count | Measure-Object -Sum).Sum)"
"missing glyphs (with voice): $($missing.Count)"

# 3) extend font: assign codes and render
[byte[]]$vf3 = Get-Entry 'font_sk.vf3_pc'
$n = [BitConverter]::ToInt32($vf3, 8); $first = [BitConverter]::ToInt32($vf3, 12)
if ($skMap.NextSlot -ne $first + $n) { throw "slot/glyph mismatch $($skMap.NextSlot) vs $($first+$n)" }
$csStart = $vf3.Length - $n * 24
$head = New-Object byte[] $csStart; [Array]::Copy($vf3, $head, $csStart)
$charRecs = New-Object byte[] ($n * 16); [Array]::Copy($vf3, $csStart, $charRecs, 0, $n * 16)
$us = New-Object byte[] ($n * 4); [Array]::Copy($vf3, $csStart + $n * 16, $us, 0, $n * 4)
$vs = New-Object byte[] ($n * 4); [Array]::Copy($vf3, $csStart + $n * 20, $vs, 0, $n * 4)
[FontExt]::HangulDx = $Dx
$rects = New-Object 'System.Collections.Generic.List[int[]]'; $masks = New-Object 'System.Collections.Generic.List[byte[,]]'
$newRecs = New-Object IO.MemoryStream; $newU = New-Object IO.MemoryStream; $newV = New-Object IO.MemoryStream
$x = 1; $y = 661; $code = $skMap.NextSlot
$missing = [int[]](@($missing | Where-Object { $_ -gt 0x100 } | Sort-Object) + @($missing | Where-Object { $_ -le 0x100 } | Sort-Object))
foreach ($cp in $missing) {
  $adv = 0
  $mask = [FontExt]::Render($cp, 'Malgun Gothic', $Em, 26, 32, $Dy, [ref]$adv)
  if ($x + $adv + 1 -gt 2047) { $x = 1; $y += 33 }
  if ($y + 32 -gt 1023) { throw 'atlas full' }
  $rects.Add(@($x, $y)); $masks.Add($mask)
  $rec = New-Object byte[] 16
  [Array]::Copy([BitConverter]::GetBytes([int]$adv), 0, $rec, 0, 4); [Array]::Copy([BitConverter]::GetBytes([int]$adv), 0, $rec, 4, 4)
  [Array]::Copy([BitConverter]::GetBytes([int16]-1), 0, $rec, 12, 2)
  $newRecs.Write($rec, 0, 16); $newU.Write([BitConverter]::GetBytes([int]$x), 0, 4); $newV.Write([BitConverter]::GetBytes([int]$y), 0, 4)
  $skMap.ToSlot[$cp] = $code; $code++
  $x += $adv + 1
}
$n2 = $n + $missing.Count
$ms = New-Object IO.MemoryStream
$ms.Write($head, 0, $head.Length); $ms.Write($charRecs, 0, $charRecs.Length); $b = $newRecs.ToArray(); $ms.Write($b, 0, $b.Length)
$ms.Write($us, 0, $us.Length); $b = $newU.ToArray(); $ms.Write($b, 0, $b.Length)
$ms.Write($vs, 0, $vs.Length); $b = $newV.ToArray(); $ms.Write($b, 0, $b.Length)
[byte[]]$newVf3 = $ms.ToArray(); [Array]::Copy([BitConverter]::GetBytes([int]$n2), 0, $newVf3, 8, 4)
"font glyphs: $n -> $n2 (atlas rows used to y=$($y+32))"

$tex = @{}
foreach ($v in 'font_sk', 'font_sk_nobdr') {
  [byte[]]$g = Get-Entry "$v.gvbm_pc"
  [FontExt]::Apply($g, 2048, 1024, $rects, $masks, 660)
  $tex[$v] = $g
}
function Set-FName([byte[]]$src, [string]$peg, [string]$nobdr) {
  $o = [byte[]]$src.Clone()
  foreach ($pair in @(@(0x28, $peg), @(0x128, $nobdr))) {
    for ($i = 0; $i -lt 0x40; $i++) { $o[$pair[0] + $i] = 0 }
    $nb = [Text.Encoding]::ASCII.GetBytes($pair[1]); [Array]::Copy($nb, 0, $o, $pair[0], $nb.Length)
  }
  return , $o
}
# Japanese slot: jap font + charlist_jp + *_jp tables (original jap.cvbm headers stay in the packfile: same size/format)
[IO.File]::WriteAllBytes("$PatchDir\jap.vf3_pc", (Set-FName $newVf3 'jap.peg' 'jap_nobdr.tga'))
[IO.File]::WriteAllBytes("$PatchDir\jap.gvbm_pc", $tex['font_sk'])
[IO.File]::WriteAllBytes("$PatchDir\jap_nobdr.gvbm_pc", $tex['font_sk_nobdr'])
$cl = [Text.Encoding]::ASCII.GetString((Get-Entry 'charlist_sk.dat')) -split "`r`n"
$body = @($cl | Where-Object { $_ -match '^\d+$' }) + @($missing | Where-Object { $_ -gt 0x100 } | ForEach-Object { "$_" })
$outCl = @($cl[0], $cl[1], $cl[2], $cl[3], "count=$($body.Count)") + $body + @('//ENDOFFILE', '')
[IO.File]::WriteAllText("$PatchDir\charlist_jp.dat", ($outCl -join "`r`n"), [Text.Encoding]::ASCII)
"charlist entries: $($body.Count)"
# 4) encode + write string tables
$still = New-Object 'System.Collections.Generic.List[int]'
foreach ($tname in $tables.Keys) {
  $t = $tables[$tname][0]; $final = $tables[$tname][1]
  foreach ($k in @($final.Keys)) { $t.Text[$k] = $skMap.Encode($final[$k], $still) }
  [IO.File]::WriteAllBytes("$PatchDir\${tname}_jp.le_strings", $t.ToBytes())
}
"unencodable after font build: $($still.Count)"
# 5) voice banks: Korean into the Japanese subtitle slot, file size unchanged
$tot = @{ banks = 0; patched = 0; noroom = 0; dropped = 0; bytes = 0 }
foreach ($pk in ($voice.Keys | ForEach-Object { $_.Split('/')[0] } | Sort-Object -Unique)) {
  $p = [SrPackS]::new("$CACHE\$pk")
  foreach ($e in $p.Entries) {
    $bk = "$pk/$($e.Name)".ToLower()
    if (-not $voice.ContainsKey($bk)) { continue }
    [byte[]]$buf = $p.Read($e)
    $d = New-Object 'System.Collections.Generic.Dictionary[string,string]'
    foreach ($k in $voice[$bk].Keys) { $d[$k] = $skMap.Encode($voice[$bk][$k], $still) }
    $s = [SrBank]::Patch($buf, $d, 3, $null)
    $tot.patched += $s.Patched; $tot.noroom += $s.NoRoom; $tot.dropped += $s.DroppedSlots
    if ($s.Patched -gt 0) { [IO.File]::WriteAllBytes("$PatchDir\$($e.Name)", $buf); $tot.banks++; $tot.bytes += $buf.Length }
  }
  $p.Dispose()
}
"voice: banks=$($tot.banks) patched=$($tot.patched) noRoom=$($tot.noroom) droppedOtherLang=$($tot.dropped) MB=$([int]($tot.bytes/1MB)) unencodable=$($still.Count)"
Get-ChildItem -LiteralPath $PatchDir | Measure-Object Length -Sum | ForEach-Object { "files=$($_.Count) bytes=$($_.Sum)" }
