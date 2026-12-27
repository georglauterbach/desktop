#! /usr/bin/env bash

systemctl --user start wlsunset.service

ssh-add "${HOME}/.ssh/keys/github" &>/dev/null
ssh-add "${HOME}/.ssh/keys/gitlab" &>/dev/null
ssh-add "${HOME}/.ssh/keys/power" &>/dev/null
ssh-add "${HOME}/.ssh/keys/tower" &>/dev/null
