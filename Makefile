.PHONY: test build install clean verify

APP := build/Mocat.app
INSTALL_DIR ?= $(HOME)/Applications
CLT_TESTING_PLUGIN := /Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing

test:
	@if [ -d "$(CLT_TESTING_PLUGIN)" ] && ! xcode-select -p 2>/dev/null | grep -q "Xcode.app"; then \
		swift test -Xswiftc -plugin-path -Xswiftc "$(CLT_TESTING_PLUGIN)"; \
	else \
		swift test; \
	fi

build:
	@./App/build.sh

verify: test build

install: build
	@set -euo pipefail; \
	if [ -z "$(INSTALL_DIR)" ] || [ "$(INSTALL_DIR)" = "/" ]; then \
		echo "Refusing to install to invalid INSTALL_DIR: '$(INSTALL_DIR)'" >&2; \
		exit 1; \
	fi; \
	mkdir -p "$(INSTALL_DIR)"; \
	pkill -TERM -x Mocat 2>/dev/null || true; \
	for _ in 1 2 3 4 5 6 7 8 9 10; do \
		pgrep -x Mocat >/dev/null 2>&1 || break; \
		sleep 0.2; \
	done; \
	if pgrep -x Mocat >/dev/null 2>&1; then \
		echo "Mocat is still running; quit it before installing." >&2; \
		exit 1; \
	fi; \
	STAGING="$$(mktemp -d "$(INSTALL_DIR)/.Mocat.install.XXXXXX")"; \
	trap 'rm -rf "$$STAGING"' EXIT; \
	ditto "$(APP)" "$$STAGING/Mocat.app"; \
	rm -rf "$(INSTALL_DIR)/Mocat.app"; \
	mv "$$STAGING/Mocat.app" "$(INSTALL_DIR)/Mocat.app"; \
	echo "Installed to $(INSTALL_DIR)/Mocat.app"

clean:
	rm -rf build .build
