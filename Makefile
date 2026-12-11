.PHONY: check package wallpaper-shaders wallpaper-noise

QSB ?= /usr/lib/qt6/bin/qsb

check:
	python3 -B scripts/check.py

package: check
	python3 -B scripts/package.py

# Build-time only; the release payload carries these baked Qt shader assets.
wallpaper-shaders:
	$(QSB) --qt6 -o lock/shaders/gaussian.frag.qsb lock/shaders/gaussian.frag
	$(QSB) --qt6 -o lock/shaders/finish.frag.qsb lock/shaders/finish.frag

wallpaper-noise:
	python3 -B scripts/build-wallpaper-noise.py
