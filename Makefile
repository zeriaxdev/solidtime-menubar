APP      := Solidtime.app
BUILD    := .build/release/SolidtimeMenuBar
CONTENTS := $(APP)/Contents

.PHONY: all build app install run clean

all: app

build:
	swift build -c release

## app assembles the bundle by hand. SwiftPM cannot produce one, and a bare
## executable would show a Dock icon and no menu bar item.
app: build
	rm -rf $(APP)
	mkdir -p $(CONTENTS)/MacOS $(CONTENTS)/Resources
	cp $(BUILD) $(CONTENTS)/MacOS/Solidtime
	cp Info.plist $(CONTENTS)/Info.plist
	codesign --force --deep --sign - $(APP)
	@echo "Built $(APP)"

install: app
	rm -rf /Applications/$(APP)
	cp -R $(APP) /Applications/
	@echo "Installed to /Applications/$(APP)"

run: app
	open $(APP)

clean:
	rm -rf .build $(APP)
