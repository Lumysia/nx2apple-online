# NPLN protobuf files

Copied from [kinnay/NPLN-Protocols](https://github.com/kinnay/NPLN-Protocols), folder `latest`, commit e55caa5385cf72f0282209e95756a71ad3911b6b (2026-03-26), without `google/protobuf` (protox ships the well-known types) and without its README. They describe the interface of Nintendo's NPLN services and were reconstructed from game binaries; [openpak/npln](https://github.com/openpak/npln) (AGPL-3.0) carries a subset of the same files. Field numbers and names are kept exactly as published, since the games' encoders decide what is on the wire.

`build.rs` compiles every file here into Rust (prost and tonic) at build time.
