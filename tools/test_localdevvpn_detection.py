"""Run the production pure Swift VPN address policy on macOS before building."""
import subprocess
import tempfile
from pathlib import Path

root=Path(__file__).resolve().parents[1]
source=(root/'AppNew/ThreeOneOSFive/helpers/LocalDevVPNBridge.swift').read_text(encoding='utf-8')
policy=source.split('// BEGIN LOCALDEVVPN DETECTION POLICY\n',1)[1].split('// END LOCALDEVVPN DETECTION POLICY',1)[0]
cases=(root/'tools/test_localdevvpn_cases.swift').read_text(encoding='utf-8')
with tempfile.TemporaryDirectory() as temporary:
    path=Path(temporary)/'VPNPolicyTests.swift'
    path.write_text('import Foundation\n'+policy+'\n'+cases,encoding='utf-8')
    subprocess.run(['swift',str(path)],check=True)
