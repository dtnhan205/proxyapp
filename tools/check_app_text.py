"""Reject accidental UTF-8 -> Windows-1252/Latin-1 mojibake in app source."""
import re
from pathlib import Path

continuations=set(chr(value) for value in range(0x80,0xc0))
for value in range(0x80,0xc0):
    try:continuations.add(bytes([value]).decode('cp1252'))
    except UnicodeDecodeError:pass
cont='['+re.escape(''.join(sorted(continuations)))+']'
pattern=re.compile('[\u00c2-\u00df]'+cont+'|[\u00e0-\u00ef]'+cont+'{2}|[\u00f0-\u00f4]'+cont+'{3}')

def damaged_fragments(text):
    result=[]
    for match in pattern.finditer(text):
        data=bytearray()
        for char in match.group():
            try:data.extend(char.encode('cp1252'))
            except UnicodeEncodeError:data.append(ord(char))
        try:fixed=data.decode('utf-8')
        except UnicodeDecodeError:continue
        if fixed!=match.group():result.append(match.group())
    return result

if __name__=='__main__':
    assert not damaged_fragments('ĐÃ KẾT NỐI · TIẾNG VIỆT · Trạng thái thiết bị · ✅')
    assert damaged_fragments('K\u00e1\u00ba\u00bfT N\u00e1\u00bb\u0090I')
    root=Path(__file__).resolve().parents[1]/'AppNew/ThreeOneOSFive'
    errors=[];count=0
    for path in root.rglob('*'):
        if path.suffix.lower() not in ('.swift','.plist','.strings'):continue
        text=path.read_text(encoding='utf-8-sig')
        count+=1
        for index,line in enumerate(text.splitlines(),1):
            if damaged_fragments(line) or '\ufffd' in line or any(0x80<=ord(char)<=0x9f for char in line):
                errors.append(str(path.relative_to(root))+':'+str(index))
    assert not errors,'Damaged text found: '+', '.join(errors)
    print('UTF-8 Vietnamese text check passed:',count,'app files.')
