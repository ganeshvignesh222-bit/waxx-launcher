# WAXX Launcher

## On a computer (Flutter installed)
    flutter create --org com.waxx --project-name waxx_launcher --platforms android app
    cp -r overlay/. app/
    rm -rf app/test
    cd app
    flutter build apk --release
APK: app/build/app/outputs/flutter-apk/app-release.apk

## Phone only (GitHub builds it)
1. Create a GitHub repository.
2. Add these files with the same folder paths, including .github/workflows/build.yml.
3. Open the Actions tab, open the finished run, download "waxx-apk" and unzip it.

## Use
Swipe up: all apps. Long-press an app: add or remove favourite. Long-press home: WAXX Settings.
