.PHONY: app universal run test test-intel test-workspace test-windows test-sessions preview proofs replay integration roster dmg-tools dmg verify guide release
app:
	Scripts/build-app.sh
universal:
	UNIVERSAL=1 Scripts/build-app.sh
run: app
	open zOrbit.app
test:
	swift test -c release
test-intel:
	Tests/Intel/run.sh
test-workspace:
	Tests/Integration/workspace.sh
test-windows:
	Tests/Integration/workspace.sh --windows
test-sessions:
	Tests/Integration/workspace.sh --sessions
preview:
	swift run -c release OrbitStudio interactive
replay:
	@swift run -c release OrbitStudio replay
proofs:
	swift run -c release OrbitStudio studies Design/Studies
	swift run -c release OrbitStudio proofs Design/Proofs
	swift run -c release OrbitStudio ordering Design/Proofs
	swift run -c release OrbitStudio paper Local/PaperProofs --system-only
	cp Local/PaperProofs/Fold-0.png Design/Proofs/Paper.png
	swift run -c release OrbitStudio ink Local/InkProofs --system-only
	cp Local/InkProofs/Apps.png Design/Proofs/InkMountains.png
	cp Local/InkProofs/WindowSelection.png Design/Proofs/
integration:
	Tests/Integration/run.sh
roster:
	Tests/Integration/run.sh --roster
dmg-tools:
	Scripts/dmg-tools.sh
dmg: universal
	Scripts/disk-image.sh
release:
	Scripts/release.sh
verify:
	Scripts/verify.sh
guide:
	python3 Scripts/export-guide.py
