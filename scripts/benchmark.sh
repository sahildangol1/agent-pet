#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -O -parse-as-library -package-name AgentPet Sources/PetCore/*.swift Tools/Benchmark.swift -o .build/benchmark
.build/benchmark "$(command -v rex)"
