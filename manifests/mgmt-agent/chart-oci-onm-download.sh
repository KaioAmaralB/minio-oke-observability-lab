#!/bin/bash

# 1. Fetch the download URL: 
LATEST_URL=$(curl -s https://api.github.com/repos/oracle-quickstart/oci-kubernetes-monitoring/releases/latest | \
             grep -oE "https://[^\"]*download/oci-onm-[0-9]+\.[0-9]+\.[0-9]+/oci-onm-[0-9]+\.[0-9]+\.[0-9]+\.tgz" | head -n 1)

# 2. Validate if the URL was found
if [ -z "$LATEST_URL" ]; then
    echo "Error: Could not find the correct oci-onm release file."
    exit 1
fi

echo "Downloading the latest version from: $LATEST_URL"

# 3. Download the file keeping the original remote name
curl -LJO "$LATEST_URL"

# 4. Validate if the file exists on disk
FILE_DOWNLOADED=$(ls oci-onm-*.tgz 2>/dev/null)

if [ $? -eq 0 ] && [ -n "$FILE_DOWNLOADED" ]; then
    echo "Download complete and validated! File: $FILE_DOWNLOADED"
else
    echo "Error: Download failed or file not found."
    exit 1
fi