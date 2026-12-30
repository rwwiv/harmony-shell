.PHONY: check package launcher-command launcher-media theme-helper wallpaper-cache wallpaper-shaders wallpaper-noise

QSB ?= /usr/lib/qt6/bin/qsb
LAUNCHER_COMMAND_OUT ?= build/harmony-launcher-command
LAUNCHER_MEDIA_OUT ?= build/harmony-launcher-media
THEME_HELPER_OUT ?= build/harmony-theme
WALLPAPER_CACHE_OUT ?= build/wallpaper-cache
Q = $(if $(filter 1,$(V)),,@)

check:
	python3 -B scripts/check.py

# Archive the committed source at HEAD after checking the working tree.
package: check
	python3 -B scripts/package.py

launcher-command:
	@printf '  CXX  harmony-launcher-command\n'
	$(Q)mkdir -p "$(dir $(LAUNCHER_COMMAND_OUT))"
	$(Q)$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -fPIC -Wall -Wextra $(LDFLAGS) -o "$(LAUNCHER_COMMAND_OUT)" \
		native/launcher-command.cpp $$(pkg-config --cflags --libs Qt6Core)

launcher-media:
	@printf '  CXX  harmony-launcher-media\n'
	$(Q)mkdir -p "$(dir $(LAUNCHER_MEDIA_OUT))"
	$(Q)$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -fPIC -Wall -Wextra $(LDFLAGS) -o "$(LAUNCHER_MEDIA_OUT)" \
		native/launcher-media.cpp native/launcher-search.cpp $$(pkg-config --cflags tinysparql-3.0) $$(pkg-config --cflags --libs Qt6Gui gio-2.0)

theme-helper:
	@printf '  CXX  harmony-theme\n'
	$(Q)mkdir -p "$(dir $(THEME_HELPER_OUT))"
	$(Q)$(CXX) $(CPPFLAGS) $(CXXFLAGS) -std=c++17 -fPIC -Wall -Wextra $(LDFLAGS) -o "$(THEME_HELPER_OUT)" \
		native/theme.cpp $$(pkg-config --cflags --libs Qt6Core)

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
