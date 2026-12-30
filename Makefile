.PHONY: all control-bundle install test
all: control-bundle

control-bundle:
	cargo build --release --locked --offline --target-dir target --bin kiroshi-control
	python3 -IB tools/bundle.py

install:
	./install.sh

test: control-bundle
	cargo test --offline --locked --all-targets
	python3 -IB -m unittest discover -s tests
	@if test -x /usr/lib/qt6/bin/qmltestrunner; then /usr/lib/qt6/bin/qmltestrunner -platform offscreen -input tests; fi
