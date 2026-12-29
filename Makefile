.PHONY: check package wallpaper-cache wallpaper-shaders wallpaper-noise

QSB ?= /usr/lib/qt6/bin/qsb
WALLPAPER_CACHE_OUT ?= build/wallpaper-cache
Q = $(if $(filter 1,$(V)),,@)

check:
	python3 -B scripts/check.py

# Archive the committed source at HEAD after checking the working tree.
package: check
	python3 -B scripts/package.py

wallpaper-cache:
	@printf '  CXX  wallpaper-cache\n'
	$(Q)mkdir -p "$(dir $(WALLPAPER_CACHE_OUT))"
	$(Q)$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -fPIC -Wall -Wextra $(LDFLAGS) -o "$(WALLPAPER_CACHE_OUT)" \
		native/wallpaper-cache.cpp $$(pkg-config --cflags --libs Qt6Gui)

# Build-time only; the release source carries these baked Qt shader assets.
wallpaper-shaders:
	$(QSB) --qt6 -o lock/shaders/kawase-down.frag.qsb lock/shaders/kawase-down.frag
	$(QSB) --qt6 -o lock/shaders/kawase-up.frag.qsb lock/shaders/kawase-up.frag
	$(QSB) --qt6 -o lock/shaders/finish.frag.qsb lock/shaders/finish.frag

wallpaper-noise:
	python3 -B scripts/build-wallpaper-noise.py
