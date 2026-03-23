# PowerShell-GIS-Ripping-Tool
Can rip GIS content from feature and map servers that refuse to connect or export in QGIS. 

This will bypass servers with query limits, permission restrictions, or other issues that restrict QGIS from connecting and exporting the data. As long as the layer is visible and responds to queries, this should work. This script will allow you to make a full copy of the feature or map server layer you're trying to archive.

After it exports, you can import all the tiles into QGIS and use the Merge Vector Layers tool to combine them back into an original file.

Full transparency, this script was written by ChatGPT and myself. Its in PowerShell because thats what I'm most experienced in. Should be easy to port it over to a Python script. I might do it at some point, I might not.

I hope this helps other people out there.
