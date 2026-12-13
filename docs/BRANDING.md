# Original branding assets

Yasomi's Y/discovery-spark geometry is original project artwork. The launcher
SVG/PNG and Windows application icon retain the existing rounded AMOLED mark.
The tray variant uses the same geometry, a tighter view box, transparent background
and primary purple for dark/light panel legibility:

- `assets/yasomi-tray.svg`: editable vector.
- `assets/yasomi-tray.png`: generated64px transparent raster.
- `assets/yasomi-tray.ico`: generated16/24/32/48/64px Windows icon layers.

The `original-branding` GitHub Actions workflow runs the standard-library generator
with `--tray-only`, checks actual ICO/PNG dimensions, renders dark/light SVG
previews and binds original artwork bytes to its source/run hashes. It requires
committed generated files to reproduce exactly. The existing launcher files are
not rewritten by this focused command. Full generator invocation still produces
launcher resources as well.

Generated artwork previews are labeled asset previews, not native application
screenshots. These files supply the requested tray artwork; they are not evidence
of a running tray service or menu. Application GUI execution belongs to the
separate native client workflows. No renderer or generator runs on the owner's PC.