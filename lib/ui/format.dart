// SPDX-License-Identifier: GPL-3.0-or-later

String megabytes(int bytes) => bytes < 1000000 ? 'less than 1 MB' : '${(bytes / 1000000).round()} MB';
