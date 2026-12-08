$ErrorActionPreference = 'Stop'
$directory = Join-Path (Split-Path $PSScriptRoot -Parent) 'docs\audits\20261208'
$inventory = Get-Content -LiteralPath (Join-Path $directory 'inventory.json') -Raw | ConvertFrom-Json
$checks = @(Get-Content -LiteralPath (Join-Path $directory 'checks.json') -Raw | ConvertFrom-Json)
if ($checks.Count -eq 0 -or @($checks | Where-Object { -not $_.pass }).Count -gt 0) {
    throw 'The report requires nonempty, successful recorded checks; do not hide failures.'
}

foreach ($section in 'characters', 'items', 'runes', 'maps') {
    $csv = ($inventory.$section | ConvertTo-Csv -Delimiter ';' -NoTypeInformation) -join "`n"
    [IO.File]::WriteAllText((Join-Path $directory "$section.csv"), "$csv`n", [Text.UTF8Encoding]::new($true))
}
$csv = ($checks | ConvertTo-Csv -Delimiter ';' -NoTypeInformation) -join "`n"
[IO.File]::WriteAllText((Join-Path $directory 'checks.csv'), "$csv`n", [Text.UTF8Encoding]::new($true))

$characters = ($inventory.characters | Select-Object id, name, abilities, preset, sprite, pack_mb | ConvertTo-Html -Fragment) -join "`n"
$runes = ($inventory.runes | Select-Object name, tree, row, legacy, patch, named_fx, description | ConvertTo-Html -Fragment) -join "`n"
$items = ($inventory.items | Select-Object name, rarity, cost, icon, holder_looks, passives, active | ConvertTo-Html -Fragment) -join "`n"
$maps = ($inventory.maps | ConvertTo-Html -Fragment) -join "`n"
$tests = ($checks | Select-Object test, character, map, summary | ConvertTo-Html -Fragment) -join "`n"
$legacyCount = @($inventory.runes | Where-Object legacy).Count
$iconCount = @($inventory.items | Where-Object icon).Count
$placeholders = ($inventory.characters | Where-Object { -not $_.sprite } | ForEach-Object name) -join ', '
$pictures = @(
    @('pta-1', 'Press the Attack: first hit', 'One gold segment is lit on the target.'),
    @('pta-2', 'Press the Attack: second hit', 'Two segments are lit; switching targets resets the marker.'),
    @('pta-3', 'Press the Attack: third hit', 'Three-part burst and the exposed-target sigil.'),
    @('pta-exposed', 'Press the Attack: lingering exposure', 'The target remains visibly marked for the six-second vulnerability.'),
    @('thunderlord', "Thunderlord's Decree: proc", 'A sky bolt, sparks and a ground blast accompany the third-hit area damage.'),
    @('thunderlord-selection', "Thunderlord's Decree: actual rune editor", 'The restored legacy keystone is selectable, not merely listed in a data file.'),
    @('comet', 'Arcane Comet: in flight', 'Actual runtime comet rendering, aimed at the hit position.'),
    @('aery', 'Summon Aery: outbound', 'Actual runtime outbound flight with dedicated Aery rendering.')
)
$gallery = ($pictures | ForEach-Object {
    $name = [System.Net.WebUtility]::HtmlEncode($_[1])
    $description = [System.Net.WebUtility]::HtmlEncode($_[2])
    "<figure><a href='images/$($_[0]).png'><img loading='lazy' src='images/$($_[0]).png' alt='$name'></a><figcaption><strong>$name</strong><br>$description</figcaption></figure>"
}) -join "`n"

$html = @"
<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Personal MOBA audit - 8 December 2026</title>
<style>
:root{color-scheme:dark;font:16px/1.6 system-ui,sans-serif;background:#101820;color:#e1e9ed}
body{max-width:1320px;margin:auto;padding:28px}h1,h2,h3,strong{color:#e8c67a}h1{line-height:1.2}
a{color:#8ed8ef}nav{display:flex;gap:20px;flex-wrap:wrap}.lead{font-size:1.14rem}
.cards,.gallery{display:grid;grid-template-columns:repeat(auto-fit,minmax(280px,1fr));gap:18px}
.card,details,.notice{background:#192733;border:1px solid #344655;border-radius:10px;padding:18px;margin:16px 0}
.card b{display:block;font-size:2rem;color:#9be0ad}.good{color:#9be0ad}.warn{border-left:5px solid #e8c67a}
figure{margin:0;background:#192733;border-radius:10px;overflow:hidden}img{width:100%;height:auto;display:block}
figcaption{padding:14px}.scroll{overflow:auto}table{border-collapse:collapse;font-size:.86rem;width:100%}
th,td{text-align:left;vertical-align:top;padding:10px;border-bottom:1px solid #344655}th{color:#e8c67a}
td{min-width:80px}summary{cursor:pointer;font-weight:bold;color:#8ed8ef}code{color:#b5e3ef}
li{margin:8px 0}.small{font-size:.87rem;color:#b5c3cc}
@media(min-width:1000px){.gallery{grid-template-columns:1fr 1fr}}
</style></head><body>
<h1>Your personal MOBA<br>Restored, checked, and illustrated</h1>
<p class="lead">8 December 2026 &middot; <code>personal-audit-20261208</code> &middot; Godot 4.7.2</p>
<p class="notice good">Changes belong to generallennart's repository and this personal branch.
Finn's main was not changed by this audit. The complete personal version is preserved in Git.</p>
<nav><a href="#fixes">What was fixed</a><a href="#visuals">Real images</a><a href="#inventory">Everything included</a>
<a href="#checks">What was tested</a><a href="#limits">Still needs human review</a></nav>
<div class="cards">
<div class="card"><b>$($inventory.characters.Count) characters</b>Complete personal roster, all with item presets.</div>
<div class="card"><b>$($inventory.items.Count) items</b>$iconCount item icons load successfully.</div>
<div class="card"><b>$($inventory.runes.Count) runes</b>Including $legacyCount legacy choices, plus the separate stat-shard system.</div>
<div class="card"><b>$($checks.Count) recorded checks</b>Targeted suites, integration scenes, local network peers, roster smoke and native capture.</div>
</div>
<h2 id="fixes">1. What was fixed</h2>
<table><thead><tr><th>Area</th><th>Before</th><th>Now</th></tr></thead><tbody>
<tr><td>Complete personal version</td><td>Features were scattered across personal main, local backups and the slimmer Finn-compatible play branch.</td>
<td>Consolidated the complete saved personal version with compatible recent engine/launcher fixes, preserving all 24 characters and personal systems.</td></tr>
<tr><td>Press the Attack: hit counter</td><td>No persistent first/second-hit marker on the enemy.</td>
<td>Following, segmented gold target marks for hits 1 and 2, a third-hit burst, and a lasting exposure sigil. Changing targets replaces the old marker.</td></tr>
<tr><td>Press the Attack: expiry</td><td>The HUD could retain stale stacks after the four-second hit window.</td>
<td>HUD and target marker expire; the exposed marker lasts six seconds and follows the affected target. Markers respect target visibility and death.</td></tr>
<tr><td>Thunderlord's Decree: availability</td><td>Missing from the slimmer play version the user had been running.</td>
<td>Restored through the complete personal rune system. ID 6362 is selectable in a valid page and visibly strikes on hit 3.</td></tr>
<tr><td>Thunderlord's Decree: timing</td><td>A refreshed timeout incorrectly allowed hits at 0, 4.9 and 9.8 seconds to proc.</td>
<td>Requires three hits inside a true rolling five-second window; preserves its authored 6.1 damage, area and shared 20-second cooldown.</td></tr>
<tr><td>Thunderlord's Decree: readability</td><td>Initial native-render capture revealed excessive white flash.</td>
<td>Reduced flash, bolt thickness and particle intensity. Final evidence uses spaced hits rather than overlapping leftover test effects.</td></tr>
<tr><td>Imported Sion</td><td>The sion pack did not activate SionKit, which only recognized scion.</td>
<td>Both IDs activate the native kit. Both variants pass the full native regression while retaining their distinct authored W radii.</td></tr>
<tr><td>Sion scoreboard</td><td>Missing scoreboard_rows interface produced runtime errors.</td>
<td>Implements the standard interface; scoreboard regression passes.</td></tr>
<tr><td>Maul / Margulon builds</td><td>The runtime content loader silently discarded their existing top-level build arrays.</td>
<td>Preserves authored item presets and explicitly rejects malformed build fields. Added valid/invalid loader regression cases.</td></tr>
<tr><td>Sion bot setup</td><td>Imported ID lacked its tank classification and native preset alias.</td>
<td>Uses the tank role and the established Scion/Sion item preset.</td></tr>
<tr><td>Consolidation compatibility</td><td>Engine branches had different projectile-look APIs and merge conflicts.</td>
<td>Kept both supported look APIs, all personal kit hooks and safe shutdown; resolved duplicate merged functions/assignments.</td></tr>
<tr><td>Personal Play.bat</td><td>A fresh launch would run the shared seven-pack installer despite the personal branch already bundling its roster.</td>
<td>Uses bundled personal packs offline without replacing them. Retains the import fingerprint and Windows CRLF fix.
Clears stale probe error codes before START, so successful cached launches also report success to the calling shell.</td></tr>
</tbody></table>
<p class="small">Validation repair, not a balance change: corrected a stale Sion test that checked for a 0.25-second stun
after waiting 1.4 seconds. It now observes the actual collision stun as it happens, plus damage, travel and charge termination.
The W boundary assertion now reads each variant's authored radius instead of assuming 525 for both.</p>
<h2 id="visuals">2. Real gameplay evidence</h2>
<p>Click an image to open its full-resolution PNG. These are native OpenGL game captures, not mockups:
the harness applies controlled hits through runtime combat and records the real VFX. Gold captions identify each test stage.</p>
<p class="notice warn"><strong>Honest visual verdict:</strong> recognizable League-inspired MOBA feedback, using this project's own rendering.
These are not identical League assets, and screenshots do not prove every animation or every rune is polished.
Several base characters still use placeholder geometry; see the remaining-work section.</p>
<div class="gallery">$gallery</div>
<h2 id="inventory">3. Everything included</h2>
<p>Inventories are exported from the <em>loaded runtime definitions</em>, not guesses from file names.
CSV files use UTF-8 with BOM and semicolons for convenient Excel import.</p>
<p><a href="characters.csv">Characters + all Q/W/E/R names + builds</a> &middot;
<a href="runes.csv">All rune choices + historical patches</a> &middot;
<a href="items.csv">All items + icons + passive/active counts</a> &middot;
<a href="maps.csv">All maps</a> &middot; <a href="checks.csv">Recorded validation checklist</a></p>
<details open><summary>Characters: $($inventory.characters.Count) &mdash; abilities, recommended item IDs and art availability</summary>
<p class="small">sprite=True means a sprite definition loaded, not that every animation was manually approved.
pack_mb is raw transferable pack size, not GPU memory. Larger packs can still be slow for first-time internet guests.</p><div class="scroll">$characters</div></details>
<details><summary>Runes: $($inventory.runes.Count), including $legacyCount legacy choices</summary>
<p class="small">row=0 is the keystone row; rows 1-3 are minor choices. legacy marks additional historical options.
patch is the project's authored historical snapshot, not a promise of current League balance.
named_fx means a dedicated RuneFx entry exists, not that its individual visuals were captured.
Utility/stat/UI runes need not have an explosive proc animation.</p><div class="scroll">$runes</div></details>
<details><summary>Items: $($inventory.items.Count), all with loaded icons</summary>
<p class="small">holder_looks counts authored equipped visual layers; zero is normal for items without a persistent body effect.
Passive counts and active=True describe data presence, not exhaustive item-by-item verification.
The downloadable CSV includes the full item descriptions.</p><div class="scroll">$items</div></details>
<details><summary>Maps: $($inventory.maps.Count)</summary><div class="scroll">$maps</div></details>
<h2 id="checks">4. What was tested</h2>
<ul>
<li>Existing suites cover runes, windups, classic/on-hit items, feedback, playtest fixes, G's kit, scoreboard/match fixes,
balance, lane/jungle units, Nad, Link/engine integration, ability tooltips, Zeri, colorblind settings, Rift, ARAM, Mayhem and ARURF.</li>
<li>Focused scenes cover shared-character attacks and Margulon's kit, Clorinde, Shadowsniper, and the newly fixed rune feedback.</li>
<li>Both Scion and imported Sion pass native Q/W/E/R, shield/recast and zombie-form checks.</li>
<li>Two-process localhost tests pass for Link networking and Mayhem reroll/pick synchronization.
Three-process character suggestions pass rejection, approval, synchronization to a late peer and session-content cleanup.</li>
<li>All 24 characters complete the general attack/Q/W/E/R smoke sequence without content or script errors.
This generic harness is observational: a failed cast against an unsuitable dummy, or zero damage from a utility spell, is not a kit failure.</li>
<li>The new PTA FX test replays the client handler and checks marker replacement without gameplay damage.
The two-process networking tests are not a dedicated remote-PTA visual proof.</li>
<li>Actual Play.bat preparation and cached startup both open responsive native game windows in the normal
play folder, return shell status 0 and close their bounded verification matches without runtime errors.
Audit exports are excluded from Godot imports so report updates do not trigger game preparation.</li>
</ul>
<details><summary>All $($checks.Count) recorded successful checks</summary><div class="scroll">$tests</div></details>
<h2 id="limits">5. Still needs human review &mdash; not hidden</h2>
<ol>
<li><strong>Art consistency:</strong> $placeholders have no loaded sprite definition and still use prototype/procedural presentation.
This audit did not redraw the entire roster or claim an official-League visual match.</li>
<li><strong>Rune visual breadth:</strong> these eight images cover PTA, Thunderlord, Comet and Aery.
The other rune entries and item body effects have not all had individual manual screenshot approval.</li>
<li><strong>Every kit interaction:</strong> broad smoke runs and focused suites are not proof of every passive, combo, map collision,
opponent matchup or exact historical balance number. Characters without focused suites still need hands-on playtesting.</li>
<li><strong>Real internet multiplayer:</strong> localhost peers are verified. Finn's separate PC, internet latency,
first-time large-pack downloads and a full-length friends match remain human tests.</li>
</ol>
<h2>6. Reproduce / play</h2>
<p>Close the previous running game, then double-click <strong>Play.bat</strong> in the personal workspace.
No shared-pack download is needed. Friends must use the same personal branch/version, not a different Finn-main build.</p>
<p>Focused regression: <code>godot_console --headless --path . res://tests/rune_feedback.tscn -- --compact=0</code></p>
<p>Capture and export: <code>godot_console --path . --windowed --resolution 1280x720 res://tests/rune_feedback.tscn -- --compact=0 --audit_shots=docs/audits/20261208/images</code></p>
<p>Rebuild this document from the recorded results and runtime inventory:
<code>pwsh -File tools\write_personal_audit.ps1</code>.
Regeneration does not rerun tests: <code>checks.json</code> is the recorded audit evidence.</p>
</body></html>
"@
[IO.File]::WriteAllText((Join-Path $directory 'index.html'), ($html -replace "`r`n", "`n"), [Text.UTF8Encoding]::new($false))
Write-Output "Wrote personal audit: $($checks.Count) recorded checks, $($inventory.characters.Count) characters, $($inventory.items.Count) items, $($inventory.runes.Count) runes."
