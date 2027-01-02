// SPDX-License-Identifier: GPL-3.0-or-later
pub extern crate tinyasr;
pub extern crate tinytranslate;

// Reference one C-API symbol from each crate so rustc keeps both ffi modules in the staticlib.
extern "C" {
    fn tinyasr_free(models: *mut core::ffi::c_void);
    fn tinytranslate_version() -> u32;
}

#[used]
static KEEP_TINYASR: unsafe extern "C" fn(*mut core::ffi::c_void) = tinyasr_free;

#[used]
static KEEP_TINYTRANSLATE: unsafe extern "C" fn() -> u32 = tinytranslate_version;
