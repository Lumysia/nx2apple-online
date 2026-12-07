#!/usr/bin/env python3
import argparse
import base64
import json
import sys

import anyio
from anynet import tls
from nintendo.nex import authentication, backend, common, matchmaking, secure, settings


_tls_init = tls.TLSContext.__init__


def _trusting_init(self):
    _tls_init(self)
    self.disable_verification()


tls.TLSContext.__init__ = _trusting_init


def id_token(pid):
    def part(value):
        return base64.urlsafe_b64encode(json.dumps(value).encode()).rstrip(b"=").decode()
    return part({"alg": "RS256"}) + "." + part({"sub": "%016x" % pid, "typ": "id_token"}) + ".sig"


def auth_info(pid):
    info = authentication.AuthenticationInfo()
    info.token = id_token(pid)
    info.ngs_version = 4
    info.token_type = 2
    info.server_version = 0
    return info


async def login(port, pid):
    s = settings.load("switch")
    s.configure("", 40603, 0)
    async with backend.connect(s, "127.0.0.1", port) as be:
        async with be.login("", auth_info=auth_info(pid)) as client:
            sc = secure.SecureConnectionClient(client)
            reg = await sc.register([common.StationURL("udp", address="10.13.0.2", port=5000, type=3)])
            print("registered", hex(pid), reg.connection_id, reg.public_station)
            assert reg.public_station["PID"] == pid


async def main():
    p = argparse.ArgumentParser()
    p.add_argument("port", type=int)
    p.add_argument("--pid", type=lambda v: int(v, 0), default=0x4E58000000000007)
    args = p.parse_args()
    await login(args.port, args.pid)
    print("ok")


if __name__ == "__main__":
    anyio.run(main)
    sys.exit(0)
