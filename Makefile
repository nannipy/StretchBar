.PHONY: build run

build:
	bash build.sh

run: build
	open build/StretchBar.app
