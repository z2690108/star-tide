"""仅在 CI 归档副本中注入固定开局与只读状态，禁止发布此副本。"""
from pathlib import Path
import subprocess
import sys

src=Path(sys.argv[1]).resolve()
assert not src.exists()
src.mkdir()
subprocess.run(['tar','-xf','-','-C',src],input=subprocess.check_output(['git','archive','HEAD']),check=True)
p=src/'main.gd'
s=p.read_text().replace('func reset():','func reset():\n\tseed(1001)')
p.write_text(s.replace('func _process(dt):','''func _process(dt):
	var debug_state=[position.x,position.y,scale.x,aiming,direction.x,direction.y,state,wave,score,menu,fast,board_h,cancel_ready]
	if OS.has_feature("web"): JavaScriptBridge.get_interface("window").tideProbe=JSON.stringify(debug_state)
'''))
