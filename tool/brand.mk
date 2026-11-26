.PHONY: brand brand-check

BRAND_PYTHON ?= python3
BRAND_TOOL_DIR := $(dir $(abspath $(lastword $(MAKEFILE_LIST))))

brand:
	$(BRAND_PYTHON) "$(BRAND_TOOL_DIR)generate_brand.py"

brand-check:
	$(BRAND_PYTHON) "$(BRAND_TOOL_DIR)generate_brand.py" --check
	$(BRAND_PYTHON) -m unittest discover -s "$(BRAND_TOOL_DIR)" -p test_generate_brand.py
