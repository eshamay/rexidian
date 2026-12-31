PREFIX ?= $(HOME)/.local
CONFIG ?= release

.PHONY: all web build test test-swift test-web test-rex test-rex-session typecheck install uninstall run clean

all: build

web/node_modules: web/package.json
	cd web && npm install --no-fund --no-audit
	@touch web/node_modules

web: web/node_modules
	cd web && npm run build

build: web
	swift build -c $(CONFIG)

test: test-swift test-web

test-swift:
	swift test

test-web: web/node_modules
	cd web && npm run typecheck && npm test

# Optional checks for developers with Rex installed.
test-rex:
	rex config check rex/rexidian.lua
	rex config check Tests/Rex/Shortcut.lua

test-rex-session: test-rex
	python3 Tests/Rex/test_session.py -v

typecheck: web/node_modules
	cd web && npm run typecheck

# Installed layout: $(PREFIX)/bin/rexidian and $(PREFIX)/share/rexidian/{index.html,mermaid.js}.
# Sources/RexidianRender/WebCore.swift looks for the page at ../share/rexidian.
install: build
	install -d "$(PREFIX)/bin" "$(PREFIX)/share/rexidian"
	install -m 0755 ".build/$(CONFIG)/rexidian" "$(PREFIX)/bin/rexidian"
	install -m 0644 web/dist/index.html web/dist/mermaid.js "$(PREFIX)/share/rexidian/"

uninstall:
	rm -f "$(PREFIX)/bin/rexidian"
	rm -rf "$(PREFIX)/share/rexidian"

run: build
	".build/$(CONFIG)/rexidian" fixtures/obsidian-sample.md

clean:
	swift package clean
	rm -rf web/dist
