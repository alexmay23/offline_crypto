.PHONY: gen analyze format format-check test check

gen:
	flutter gen-l10n

analyze:
	flutter analyze

format:
	dart format lib test

format-check:
	dart format --set-exit-if-changed lib test

test:
	flutter test

check: analyze format-check test
