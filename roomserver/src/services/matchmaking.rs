use super::{Caller, Handled, State};
use crate::nex::result;
use crate::nex::stream::{Reader, Writer};
use crate::server::Hub;

#[derive(Default)]
pub struct Gatherings {}

pub fn call(_hub: &Hub, _caller: &Caller, _protocol: u16, _method: u32, _r: &mut Reader, _w: &mut Writer) -> Handled {
    Err(result::NOT_IMPLEMENTED)
}

pub fn leave_all(_hub: &Hub, _state: &mut State, _pid: u64) {}
