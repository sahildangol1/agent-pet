#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
sed '/^import PetCore$/d' Sources/PetCore/*.swift Sources/AgentPet/Overlay.swift Tools/Preview.swift >.build/preview.swift
swift -swift-version 6 -package-name AgentPet .build/preview.swift
