from pathlib import Path
import hashlib
import re
import zipfile
root=Path(__file__).resolve().parents[1]
# Explicit release contents. Keep development files and local data outside the ZIP.
files = [
    'config.lua',
    'Scripts/response_buffer.lua', 'Scripts/response_quick_equip.lua', 'Scripts/response_effigies.lua',
    'Scripts/responsiveness.lua', 'Scripts/response_playback.lua', 'Scripts/response_equipment.lua', 'Scripts/response_movement.lua', 'Scripts/response_menus.lua',
    'Scripts/main.lua', 'Scripts/settings.lua', 'Scripts/durability.lua',
    'Scripts/equipment_layout.lua', 'Scripts/unarmed.lua', 'Scripts/craft_loop.lua', 'Scripts/craft_ring.lua',
    'Scripts/craft_time.lua', 'Scripts/supply_markers.lua', 'Scripts/bosses.lua',
    'Scripts/boss_markers.lua', 'Scripts/tower_markers.lua', 'Scripts/collections.lua',
    'Scripts/collection_count.lua', 'Scripts/config_file.lua', 'Scripts/settings_schema.lua',
    'Scripts/settings_tab.lua', 'Scripts/effigy_picker.lua', 'Scripts/settings_buttons.lua', 'Scripts/placement_picker.lua',
    'Scripts/words.lua', 'Scripts/mods_tab.lua', 'Scripts/inventory.lua', 'Scripts/ammo_slot.lua',
    'Scripts/palished.lua', 'Scripts/palatable_link.lua', 'Scripts/palatable_wire.lua',
    'Scripts/server.lua', 'Scripts/server_spheres.lua', 'Scripts/server_ammo.lua',
    'Scripts/server_ammo_extra.lua', 'Scripts/server_ammo_sort.lua', 'Scripts/server_link.lua',
    'Scripts/server_slot_back.lua', 'Scripts/compass_slot.lua', 'Scripts/effigy_discovery.lua',
    'Scripts/collection_hud.lua', 'Scripts/collection_view.lua', 'Scripts/minimap_keys.lua',
    'Scripts/minimap_markers.lua', 'Scripts/minimap_layout.lua', 'Scripts/minimap_panels.lua',
    'Scripts/minimap_light.lua', 'Scripts/minimap_players.lua', 'Scripts/minimap_pals.lua',
    'Scripts/minimap_places.lua', 'Scripts/minimap_bosses.lua', 'Scripts/minimap_underground.lua', 'Scripts/minimap.lua',

    'Icons/supply-crate.png', 'Icons/supply-meteorite.png', 'Icons/collection-note.png',
    'Icons/minimap-round.png', 'Icons/minimap-square.png', 'Icons/minimap-round-frame.png',
    'Icons/minimap-square-frame.png', 'Icons/minimap-effigy.png', 'Icons/minimap-check.png',
    'Icons/minimap-pal.png', 'Icons/minimap-alpha.png', 'Icons/minimap-glow.png', 'Icons/minimap-spark.png',

    *(f'Icons/minimap-{kind}-{step}.png' for kind in ('catch', 'alpha') for step in range(6)),

    'Pictures/settings-hud.jpg', 'Pictures/settings-compass.jpg',
    'Pictures/settings-effigies-all.jpg', 'Pictures/settings-effigies-off.jpg',
    'Pictures/settings-effigies-compact.jpg', 'Pictures/settings-layout-normal.jpg',
    'Pictures/settings-layout-compact.jpg', 'Pictures/settings-spheres.mp4',
    'Pictures/settings-spheres.jpg',

    'enabled.txt', 'INSTALL.txt', 'LICENSE.txt',
]

# the version is written once, in Scripts/palished.lua; no version, no zip
found=re.search(r'^M\.VERSION\s*=\s*"([^"]+)"',(root/'Scripts/palished.lua').read_text(),re.M)
if not found: raise SystemExit('package.py: no M.VERSION in Scripts/palished.lua')
version=found.group(1)
out=root/f'build/Palished-{version}.zip'
out.parent.mkdir(exist_ok=True)
with zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED) as z:
    for name in files:
        info=zipfile.ZipInfo('Palished/'+name,(2026,11,8,0,0,0))
        info.compress_type=zipfile.ZIP_DEFLATED
        info.external_attr=0o100644<<16
        z.writestr(info,(root/name).read_bytes())
with zipfile.ZipFile(out) as z:
    assert z.testzip() is None
    assert sorted(z.namelist())==sorted('Palished/'+n for n in files)
sha=hashlib.sha256(out.read_bytes()).hexdigest()
out.with_suffix('.zip.sha256').write_text(sha+'  '+out.name+'\n')
print(out.name,sha)
