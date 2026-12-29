mod calendar;

pub use calendar::business_day_window;

#[derive(Clone, Copy, Debug, Eq, PartialEq)]
pub enum ServiceType {
    Warranty,
    ServiceRepair,
    ManufacturerWarranty,
    OneForOne,
    DropWater,
    ServiceWarranty,
    DropWaterUnfallen,
    Assessment,
}

impl ServiceType {
    pub const ALL: [Self; 8] = [
        Self::Warranty, Self::ServiceRepair, Self::ManufacturerWarranty, Self::OneForOne,
        Self::DropWater, Self::ServiceWarranty, Self::DropWaterUnfallen, Self::Assessment,
    ];

    pub fn label(self) -> &'static str {
        match self {
            Self::Warranty => "Bảo hành",
            Self::ServiceRepair => "Sửa chữa dịch vụ",
            Self::ManufacturerWarranty => "Bảo hành hãng",
            Self::OneForOne => "Bảo hành 1 đổi 1",
            Self::DropWater => "Bảo hành RV-RN",
            Self::ServiceWarranty => "Bảo hành dịch vụ",
            Self::DropWaterUnfallen => "Bảo hành RV-RN (chưa rơi)",
            Self::Assessment => "Thẩm định",
        }
    }

    pub fn from_label(label: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|service| service.label() == label)
    }

    pub fn turnaround_days(self) -> (u32, u32) {
        match self {
            Self::Assessment | Self::OneForOne | Self::DropWaterUnfallen => (5, 7),
            _ => (7, 14),
        }
    }
}

mod models;
pub use models::{import_legacy_orders, LocalNote, WarrantyOrder};
