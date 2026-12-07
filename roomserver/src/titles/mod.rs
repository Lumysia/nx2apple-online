mod clubhouse;

pub struct Title {
    pub name: &'static str,
    pub title_id: u64,
    pub nex_version: u32,
}

pub const ALL: &[Title] = &[clubhouse::TITLE];

pub fn find(title_id: u64) -> Option<&'static Title> {
    ALL.iter().find(|t| t.title_id == title_id)
}
