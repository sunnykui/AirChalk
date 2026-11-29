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
	@grep -rniE "presentify|rampatra|softal" --exclude=smoke-test.sh --exclude=Makefile Sources Tests scripts docs Info.plist Package.swift LICENSE .github AGENTS.md CLAUDE.md README.md README_zh.md CONTRIBUTING.md CHANGELOG.md SECURITY.md; \
	rc=$$?; if [ $$rc -eq 0 ]; then echo "ERROR: Naming hygiene check matched forbidden token." >&2; exit 1; elif [ $$rc -ne 1 ]; then exit $$rc; fi
	@echo "Naming hygiene audit passed."

clean:
	swift package clean
	rm -rf build dist
