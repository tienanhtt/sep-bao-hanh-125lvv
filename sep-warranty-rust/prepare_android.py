from pathlib import Path
import shutil, re, os

root = Path(__file__).resolve().parent
src = root.parent / 'sep-warranty-android'
import sys
oppo = '--findx9' in sys.argv
out = root / ('android-findx9' if oppo else 'android-build')
out.mkdir(exist_ok=True)
for name in ['settings.gradle.kts','build.gradle.kts','gradlew.bat','gradle.properties','app/build.gradle.kts']:
    (out/name).parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src/name,out/name)
for name in ['gradle','app/src/main']:
    shutil.copytree(src/name,out/name,dirs_exist_ok=True)
app = out/'app/build.gradle.kts'
text = app.read_text('utf-8').replace('versionCode = 9','versionCode = 10').replace('versionName = "1.6.0"','versionName = "1.6.1"')
if oppo:
    text = text.replace('versionCode = 10','versionCode = 16').replace('1.6.1"', '1.6.7"')
    text = text.replace('defaultConfig {','defaultConfig {\n    ndk { abiFilters.add("arm64-v8a") }')
    text = text.replace('release {','release {\n      signingConfig = signingConfigs.getByName("debug")')
    text = text.replace('  packaging {', '''  signingConfigs.getByName("debug") {
    enableV1Signing = true
    enableV2Signing = true
    enableV3Signing = true
  }
  packaging {
    jniLibs.useLegacyPackaging = true''')

props = next((p for p in (src/'local.properties',src.parent.parent/'sep-warranty-android/local.properties') if p.exists()),None)
if '--private-sync' in sys.argv:
    if not oppo or not props:
        raise RuntimeError('Private Android configuration unavailable')
    source_path = props.resolve().as_posix()
    assert text.count('rootProject.file("local.properties")') == 1
    text = text.replace('rootProject.file("local.properties")', 'rootProject.file("'+source_path+'")')
    text = text.replace('android {', '''check(listOf("firebase.projectId", "firebase.webApiKey", "firebase.syncEmail", "firebase.syncPassword")
    .all { !localProps.getProperty(it).isNullOrBlank() }) { "Incomplete local Firebase settings" }
android {''', 1)
app.write_text(text,encoding='utf-8')
k = out/'app/src/main/kotlin/com/cps/sepwarranty'
models = k/'domain/WarrantyModels.kt'
text = models.read_text('utf-8')
models.write_text(text[:text.index('fun computeStockEta')] + text[text.index('data class EvaluatedWarrantyOrder'):text.index('object WarrantyAnalyzer')],encoding='utf-8')
shutil.copyfile(root/'RustCore.kt',k/'domain/RustCore.kt')
cloud = k/'data/remote/FirestoreSyncClient.kt'
text = cloud.read_text('utf-8')
cloud.write_text(text[:text.index('class FirestoreSyncClient')] + (root/'CloudAdapter.kt').read_text('utf-8'),encoding='utf-8')
public = [] if not props else [line for line in props.read_text('latin1').splitlines() if re.match(r'^firebase\.(projectId|webApiKey|syncEmail)=',line)]
(out/'local.properties').write_text('sdk.dir='+Path(os.environ['ANDROID_HOME']).as_posix()+'\n'+'\n'.join(public)+'\n',encoding='latin1')
repo = k/'data/WarrantyRepository.kt'
text = repo.read_text('utf-8').replace('import kotlinx.coroutines.flow.Flow\n', 'import kotlinx.coroutines.flow.Flow\nimport kotlinx.coroutines.flow.flowOn\n')
start = text.index('            orderEntities.map')
end = text.index('    fun observeCustomHolidays',start)
body = text[start:text.index('                WarrantyAnalyzer.evaluate(',start)].replace('orderEntities.map','val items = orderEntities.map')
repo.write_text(text[:start] + body + '''                raw to note
            }
            WarrantyAnalyzer.batch(items, today, allHolidays)
        }.flowOn(kotlinx.coroutines.Dispatchers.Default)
    }

''' + text[end:],encoding='utf-8')
if '--private-sync' in sys.argv:
    # The existing settings screen should never receive the default password.
    text = repo.read_text('utf-8').replace('?: BuildConfig.FIREBASE_SYNC_PASSWORD', '?: ""')
    repo.write_text(text,encoding='utf-8')