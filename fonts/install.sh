#!/usr/bin/env bash

if [[ "$(uname -s)" == "Linux" ]] && ! dpkg -s fonts-powerline &> /dev/null; then
  sudo apt-get install -y fonts-powerline
fi
