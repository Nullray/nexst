"""Prepare a private copy of the Nanhu legacy XDMA module for slot 1."""
from pathlib import Path
import sys
d=Path(sys.argv[1])
p=d/'xdma_mod.c'
s=p.read_text()
a=s.index('{',s.index('static const struct pci_device_id pci_ids[]'))
b=s.index('};',a)
s=s[:a]+'{\n { PCI_DEVICE(0x10ee, 0x903f), },\n {0,}\n'+s[b:]
a=s.index('xpdev = xpdev_alloc(pdev);',s.index('static int probe_one('))
s=s[:a]+'if (strcmp(pci_name(pdev), "0000:3b:00.0")) return -ENODEV;\n\t'+s[a:]
p.write_text(s.replace('"xdma"', '"nm37dma"'))
p=d/'xdma_cdev.h'
p.write_text(p.read_text().replace('"xdma"', '"nm37dma"'))
p=d/'Makefile'
p.write_text(p.read_text().replace('TARGET_MODULE:=xdma','TARGET_MODULE:=nm37dma'))
