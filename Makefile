.PHONY: app test run install self-test

APP = build/LockDockLock.app

app:
	./scripts/build-app.sh

test:
	swift test

run: app
	-pkill -x LockDockLock
	open $(APP)

install: app
	-pkill -x LockDockLock
	rm -rf /Applications/LockDockLock.app
	ditto $(APP) /Applications/LockDockLock.app
	open /Applications/LockDockLock.app

# Moves the pointer and the Dock around for a few seconds.
self-test: app
	-pkill -x LockDockLock
	@rm -f build/self-test.log && touch build/self-test.log
	open -W -n --stdout build/self-test.log --stderr build/self-test.log $(APP) --args --self-test
	@cat build/self-test.log
	@grep -q PASS build/self-test.log && ! grep -q FAIL build/self-test.log
