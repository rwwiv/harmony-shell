.PHONY: check package

check:
	python3 -B scripts/check.py

package: check
	python3 -B scripts/package.py
