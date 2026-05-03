#!/bin/bash

# Driftly Lightroom Plugin GitHub Setup Script

# Ensure we are in the correct directory
cd "$(dirname "$0")"

echo "🚀 Initializing Git repository..."
git init

echo "📝 Adding files..."
git add .

echo "💾 Committing files..."
git commit -m "Initial commit: Driftly Lightroom Plugin"

echo "🔖 Setting branch to main..."
git branch -M main

echo "🔗 Connecting to GitHub..."
# Note: Ensure you have created the repo on GitHub first!
git remote add origin https://github.com/theodorebeaupre-prog/driftly-lightroom-plugin.git

echo "📤 Pushing to GitHub..."
git push -u origin main

echo "✅ Setup complete!"
