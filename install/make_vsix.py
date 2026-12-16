"""Build install/azra-vibe.vsix from editors/vscode without npm/vsce."""

import json
import os
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
EXT = os.path.join(ROOT, "editors", "vscode")
OUT = os.path.join(HERE, "azra-vibe.vsix")

with open(os.path.join(EXT, "package.json"), encoding="utf-8") as package_file:
    VERSION = json.load(package_file)["version"]

MANIFEST = f"""<?xml version="1.0" encoding="utf-8"?>
<PackageManifest Version="2.0.0" xmlns="http://schemas.microsoft.com/developer/vsx-schema/2011">
  <Metadata>
    <Identity Language="en-US" Id="azra-vibe" Version="{VERSION}" Publisher="azravibe" />
    <DisplayName>Azravibe (.vibe) Language Support</DisplayName>
    <Description>Syntax highlighting and language server support for Azravibe.</Description>
    <Tags>azra,vibe,programming-language</Tags>
    <Categories>Programming Languages</Categories>
  </Metadata>
  <Installation><InstallationTarget Id="Microsoft.VisualStudio.Code" /></Installation>
  <Dependencies />
  <Assets>
    <Asset Type="Microsoft.VisualStudio.Code.Manifest" Path="extension/package.json" Addressable="true" />
  </Assets>
</PackageManifest>
"""

CONTENT_TYPES = """<?xml version="1.0" encoding="utf-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="json" ContentType="application/json" />
  <Default Extension="js" ContentType="application/javascript" />
  <Default Extension="md" ContentType="text/markdown" />
  <Default Extension="vsixmanifest" ContentType="application/xml" />
</Types>
"""

with zipfile.ZipFile(OUT, "w", zipfile.ZIP_DEFLATED) as zf:
    zf.writestr("extension.vsixmanifest", MANIFEST)
    zf.writestr("[Content_Types].xml", CONTENT_TYPES)
    for rel in (
        "package.json", "extension.js", "language-configuration.json",
        "README.md", "syntaxes/vibe.tmLanguage.json",
    ):
        zf.write(os.path.join(EXT, rel), "extension/" + rel)

print("wrote", OUT, os.path.getsize(OUT))
