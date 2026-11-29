set -euo pipefail
mkdir -p proof
adb shell wm size 1080x1920
adb shell wm density 420
adb install -r android/app/build/outputs/apk/debug/app-debug.apk
adb shell am start -W -n com.texasprogram.app.preview/com.texasprogram.app.LensCheckActivity
sleep 2
adb shell uiautomator dump /sdcard/tabs.xml
adb pull /sdcard/tabs.xml proof/before.xml
read x y target <<< "$(python3 - <<'PY'
import re,xml.etree.ElementTree as E
items=[n for n in E.parse('proof/before.xml').iter('node') if n.attrib.get('content-desc') in ['Главное','Друзья','Home','Friends']]
assert len(items)==2,[n.attrib for n in items]
def point(n):
 a,b,c,d=map(int,re.findall(r'\d+',n.attrib['bounds']))
 return (a+c)//2,(b+d)//2
first,last=sorted(point(n) for n in items);print(*first,last[0])
PY
)"
adb exec-out screencap -p >proof/rest.png
adb shell input motionevent DOWN "$x" "$y"
adb shell input motionevent MOVE "$target" "$y"
sleep 1
adb exec-out screencap -p >proof/lift.png
adb shell input motionevent UP "$target" "$y"
sleep 1
adb exec-out screencap -p >proof/end.png
adb shell uiautomator dump /sdcard/tabs.xml
adb pull /sdcard/tabs.xml proof/after.xml
grep -q 'COMMUNITY / 1' proof/after.xml
