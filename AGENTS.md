# desktop - Agent Guide

This project contains the configuration of my personal desktop.

## Repository Layout

|Path|Purpose|
|:-|:-|
|`.github/`|GitHub-related content like CI/CD, issues, etc.|
|`cspell.config.yaml`|Spell-check configuration|
|`README.md`|Project description|
|`data/examples/`|example configurations that are not installed automatically|
|`data/home/`|files that go one-to-one into `${HOME}`|
|`data/manuals/`|written manuals for all kinds of work on the desktop|
|`programs/`|contains all code I build from source for my desktop|
|`tests/`|Tests for the scripts; run `bash tests/run.sh`|

## Custom-Built Programs

I build most of my Wayland-based desktop applications, libraries and associated tools from source in a container. This container, described by [`programs/Containerfile`](./programs/Containerfile), uses scripts in [`programs/commands/`](./programs/commands/) to build projects like `wayland-protocols`, `SwayFX`, `Alacritty`, ..., when the container image itself is built. Afterwards, the content of the container's `/usr/local/` directory is copied onto the host file system and linked into the host's `/usr/local/` directory. The scripts to do that live in [`programs/scripts/`](./programs/scripts/).
