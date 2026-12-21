use windows::Win32::{Devices::Display::*, Foundation::LUID, Graphics::Gdi::{GetMonitorInfoW, HMONITOR, MONITORINFOEXW}};

#[derive(Clone, Copy)]
pub(super) struct Target(LUID, u32);

#[repr(C)]
struct ColorInfo {
    header: DISPLAYCONFIG_DEVICE_INFO_HEADER,
    flags: u32,
    encoding: u32,
    bits: u32,
    mode: u32,
}

// Private Windows SET_SDR_WHITE_LEVEL packet. Keep its size and commit flag explicit.
#[repr(C)]
struct SetWhite {
    header: DISPLAYCONFIG_DEVICE_INFO_HEADER,
    level: u32,
    commit: u32,
}

fn percent(raw: u32) -> u32 {
    (raw.clamp(1000, 6000) - 1000 + 25) / 50
}

impl Target {
    fn header<T>(self, kind: DISPLAYCONFIG_DEVICE_INFO_TYPE) -> DISPLAYCONFIG_DEVICE_INFO_HEADER {
        DISPLAYCONFIG_DEVICE_INFO_HEADER { r#type: kind, size: size_of::<T>() as u32, adapterId: self.0, id: self.1 }
    }

    fn active(self) -> bool {
        // GET_ADVANCED_COLOR_INFO_2 distinguishes HDR (2) from wide gamut SDR.
        let mut info = ColorInfo { header: self.header::<ColorInfo>(DISPLAYCONFIG_DEVICE_INFO_TYPE(15)), flags: 0, encoding: 0, bits: 0, mode: 0 };
        unsafe {
            if DisplayConfigGetDeviceInfo(&mut info.header) == 0 {
                return info.mode == 2;
            }
            info.header = self.header::<DISPLAYCONFIG_GET_ADVANCED_COLOR_INFO>(DISPLAYCONFIG_DEVICE_INFO_GET_ADVANCED_COLOR_INFO);
            DisplayConfigGetDeviceInfo(&mut info.header) == 0 && info.flags & 2 != 0
        }
    }

    pub(super) fn raw(self) -> Option<u32> {
        let mut data = DISPLAYCONFIG_SDR_WHITE_LEVEL {
            header: self.header::<DISPLAYCONFIG_SDR_WHITE_LEVEL>(DISPLAYCONFIG_DEVICE_INFO_GET_SDR_WHITE_LEVEL),
            SDRWhiteLevel: 0,
        };
        (unsafe { DisplayConfigGetDeviceInfo(&mut data.header) } == 0).then_some(data.SDRWhiteLevel)
    }

    pub(super) fn read(self) -> Option<u32> {
        self.raw().map(percent)
    }

    pub(super) fn set(self, value: u32) -> bool {
        let packet = SetWhite {
            header: self.header::<SetWhite>(DISPLAYCONFIG_DEVICE_INFO_TYPE(-18)),
            level: 1000 + value.min(100) * 50,
            commit: 1,
        };
        self.active() && unsafe { DisplayConfigSetDeviceInfo(&packet.header) == 0 }
    }
}

pub(super) fn target(monitor: HMONITOR) -> Option<Target> {
    let mut info = MONITORINFOEXW::default();
    info.monitorInfo.cbSize = size_of::<MONITORINFOEXW>() as u32;
    unsafe {
        GetMonitorInfoW(monitor, &mut info.monitorInfo).ok().ok()?;
        let (mut n, mut m) = (0, 0);
        let flags = QDC_ONLY_ACTIVE_PATHS;
        if GetDisplayConfigBufferSizes(flags, &mut n, &mut m).0 != 0 {
            return None;
        }
        let mut paths = vec![DISPLAYCONFIG_PATH_INFO::default(); n as usize];
        let mut modes = vec![DISPLAYCONFIG_MODE_INFO::default(); m as usize];
        if QueryDisplayConfig(flags, &mut n, paths.as_mut_ptr(), &mut m, modes.as_mut_ptr(), None).0 != 0 {
            return None;
        }
        for path in &paths[..n as usize] {
            let source = Target(path.sourceInfo.adapterId, path.sourceInfo.id);
            let mut name = DISPLAYCONFIG_SOURCE_DEVICE_NAME {
                header: source.header::<DISPLAYCONFIG_SOURCE_DEVICE_NAME>(DISPLAYCONFIG_DEVICE_INFO_GET_SOURCE_NAME),
                ..Default::default()
            };
            if DisplayConfigGetDeviceInfo(&mut name.header) == 0 && name.viewGdiDeviceName == info.szDevice {
                let target = Target(path.targetInfo.adapterId, path.targetInfo.id);
                if target.active() {
                    return Some(target);
                }
            }
        }
    }
    None
}

#[test]
fn sdr_slider() {
    assert_eq!([0, 1000, 3000, 6000, 7000].map(percent), [0, 0, 40, 100, 100]);
}
