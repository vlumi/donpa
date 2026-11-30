# Donpa — command-line build/run/test, so you never have to open Xcode.
#
# The shared targets — generate, build, test, lint, the release lane, the App
# Store listing and screenshot sync — come from slipway (Scripts/slipway,
# configured by slipway.yml; see its README.md). This Makefile adds Donpa's
# own: running and the demo, screenshot capture, the UI tests and perf probe,
# and the Game Center achievement sync. Run `make` (or `make help`) to list
# them all.

include Scripts/slipway/slipway.mk

##@ Run

# Signed Debug builds to run. slipway's build-* are the unsigned compile check;
# unsigned, the app has no keychain and no sandbox container.
.PHONY: app-ios app-mac
app-ios: $(SLIPWAY_XCODEPROJ)
	@Scripts/build-app.sh ios

app-mac: $(SLIPWAY_XCODEPROJ)
	@Scripts/build-app.sh macos

.PHONY: run-mac
run-mac: $(SLIPWAY_XCODEPROJ)  ## Build + launch the macOS app
	@Scripts/run.sh

.PHONY: run-iphone
run-iphone: $(SLIPWAY_XCODEPROJ)  ## Build + launch on an iPhone simulator (DEVICE="SE" / "17 Pro" to pick)
	@Scripts/run-ios.sh iphone "$(DEVICE)"

.PHONY: run-ipad
run-ipad: $(SLIPWAY_XCODEPROJ)  ## Build + launch on an iPad simulator (DEVICE="Air" / "13-inch" to pick)
	@Scripts/run-ios.sh ipad "$(DEVICE)"

# UI tests are local-only (CI never runs `xcodebuild test`); they drive the
# built iOS app in a simulator.
.PHONY: uitest
uitest: $(SLIPWAY_XCODEPROJ)  ## Run the local-only iOS UI tests (simulator)
	@Scripts/uitest.sh

.PHONY: perf
perf: app-mac  ## Headless macOS perf probe (CPU% + Time Profiler trace) of a heavy XXXL board
	@Scripts/perf-profile.sh

##@ Demo & screenshot capture
##~ Screenshot refresh: make shots → make asc-screenshots → make asc-screenshots-apply

# App Store screenshots — see Scripts/asc/SCREENSHOTS.md. `make shots` is the
# whole flow: it launches the demo per language, prompts what to stage, and
# captures each shot itself, canonically named under shots/<platform>/<lang>/.
# The demo-* targets just launch the app for freehand poking.
.PHONY: shots
shots:  ## Guided screenshot capture: PLATFORM=iphone|duo|ipad|mac [LANGS=en,fi,ja] [OUT=shots]
	@Scripts/shoot.sh

.PHONY: demo-freeze
demo-freeze:  ## Commit the Mac demo's current boards as the seeded saves (stage in-app, quit, run this)
	@src="$$HOME/Library/Containers/fi.misaki.donpa/Data/tmp/donpa-demo/saves"; \
	ls "$$src"/save-*.json >/dev/null 2>&1 || { echo "No demo saves found — stage boards in 'make demo-mac' first."; exit 1; }; \
	cp -v "$$src"/*.json Scripts/asc/demo-saves/
	@echo "Frozen. Commit Scripts/asc/demo-saves to ship these boards."

.PHONY: demo-iphone
demo-iphone: app-ios  ## Launch the iPhone simulator in demo mode (DEMO_LANG=en|fi|ja)
	@PLATFORM=iphone Scripts/demo.sh

.PHONY: demo-duo
demo-duo: app-ios  ## Launch the iPhone Duo simulator in demo mode (DEMO_LANG=en|fi|ja)
	@PLATFORM=duo Scripts/demo.sh

.PHONY: demo-ipad
demo-ipad: app-ios  ## Launch the iPad simulator in demo mode (DEMO_LANG=en|fi|ja)
	@PLATFORM=ipad Scripts/demo.sh

.PHONY: demo-mac
demo-mac: app-mac  ## Launch the Mac app in demo mode (DEMO_LANG=en|fi|ja)
	@PLATFORM=mac Scripts/demo.sh

.PHONY: shots-organize
shots-organize:  ## Rename raw freehand screenshots by capture order (local): DIR=<folder> PLATFORM=iphone|duo|ipad|mac [LANGS=en,fi,ja]
	@Scripts/asc/run.sh organize $${PLATFORM:-iphone} $(DIR) $(if $(LANGS),--langs=$(LANGS),)

##@ App Store
##~ Achievements: edit achievements.json → make medals → make asc-achievements → -apply, then make asc-achievements-review-apply to add them to a review

# Game Center achievements — Donpa's own App Store Connect tooling (slipway
# carries the listing and screenshot sync). The runner self-manages a venv (deps
# in Scripts/asc/requirements.txt); achievements.json is the source of truth.
.PHONY: medals
medals:  ## Render the 29 achievement medal PNGs into Scripts/asc/medals
	@DONPA_MEDAL_ASC="$(CURDIR)/Scripts/asc/medals" DONPA_REPO_ROOT="$(CURDIR)" \
		swift test --package-path Packages/DonpaCore \
		--filter MedalGalleryRender/testRenderASCImages
	@echo "Rendered $$(ls Scripts/asc/medals/*.png | wc -l | tr -d ' ') medals."

.PHONY: asc-achievements-status
asc-achievements-status:  ## List Game Center achievements + completeness (reads ASC)
	@Scripts/asc/run.sh status

.PHONY: asc-achievements
asc-achievements:  ## Show what differs between achievements.json and ASC (dry run)
	@Scripts/asc/run.sh sync $(ARGS)

.PHONY: asc-achievements-apply
asc-achievements-apply:  ## Push achievements.json text/points changes to ASC (add ARGS="--images ..." for images)
	@Scripts/asc/run.sh sync --apply $(ARGS)

.PHONY: asc-achievements-review
asc-achievements-review:  ## Show which achievements would be added to review (dry run)
	@Scripts/asc/run.sh sync --release

.PHONY: asc-achievements-review-apply
asc-achievements-review-apply:  ## Add all achievements to review (create release records)
	@Scripts/asc/run.sh sync --release --apply
