APP := macos/build/CGStatusBar.app

.PHONY: app install test dump

app:
	macos/scripts/build-app.sh

install: app
	-pkill -x CGStatusBar
	rm -rf /Applications/CGStatusBar.app
	ditto $(APP) /Applications/CGStatusBar.app
	open /Applications/CGStatusBar.app

test:
	cd macos && swift test

dump:
	cd macos && swift run CGStatusBar --dump
