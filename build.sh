name: Build GTok dylib

on:
  push:
  workflow_dispatch:

jobs:
  build:
    runs-on: macos-14
    steps:
      - uses: actions/checkout@v4

      - name: Build dylib
        run: bash build.sh

      - uses: actions/upload-artifact@v4
        with:
          name: GTok-dylib
          path: build/GTok.dylib
