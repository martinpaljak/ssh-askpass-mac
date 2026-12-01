# SPDX-FileCopyrightText: 2026 Martin Paljak
# SPDX-License-Identifier: BSD-2-Clause
#
# make reuse    check SPDX license and copyright information (reuse lint)

.PHONY: reuse

reuse:
	reuse --no-multiprocessing lint
