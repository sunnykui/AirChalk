.PHONY: build release test coverage icon app package smoke audit clean

build:
	swift build

release:
	swift build -c release

test:
	swift test

coverage:
	swift test --enable-code-coverage

icon:
	swift scripts/generate-icon.swift Resources/AppIcon.icns

app:
	./scripts/build-app.sh release

package:
	./scripts/package-release.sh

smoke: app
	./scripts/smoke-test.sh build/AirChalk.app

audit:
	@! grep -rniE "presentify|rampatra|softal" Sources Tests Info.plist Package.swift .github README.md README_zh.md CONTRIBUTING.md CHANGELOG.md SECURITY.md
	@echo "Naming hygiene audit passed."

clean:
	swift package clean
	rm -rf build dist
