#!/usr/bin/env python
# Galaxy overlay_images 0.0.4+galaxy4 (BMCV/galaxy-image-analysis commit ff603a3, MIT), seg_contour method,
# with the GTN workflow's settings: contours, thickness 2, red; labels not drawn.
# Two vendored sources follow, each with its own provenance, then the task settings.

# ---------------------------------------------------------------------------------------------------
# Vendored from tools/overlay_images/contours.py
# Copyright (c) 2017-2023 Leonid Kostrykin, Biomedical Computer Vision Group, Heidelberg University.
# Distributed under the MIT license. See LICENSE.md in the module directory.
# ---------------------------------------------------------------------------------------------------
import numpy as np
import skimage.morphology as morph


class ContourPaint:
    """Yields masks corresponding to contours of objects.

    :param fg_mask: Binary mask of the image foreground. Any contour never overlaps the image foreground except of those image regions corresponding to the contoured object itself.
    :param thickness: The thickness of the contour (width, in pixels).
    :param where: The position of the contour (``inner``, ``center``, or ``outer``).
    """

    def __init__(self, fg_mask, thickness, where='center'):
        assert where in ('inner', 'center', 'outer')
        self.fg_mask = fg_mask
        self.where = where
        self.thickness = thickness
        if where == 'inner':
            self.selem_inner = morph.disk(self.thickness)
            self.selem_outer = None
        elif where == 'center':
            self.selem_inner = morph.disk(self.thickness - self.thickness // 2)
            self.selem_outer = morph.disk(self.thickness // 2)
        elif where == 'outer':
            self.selem_inner = None
            self.selem_outer = morph.disk(self.thickness)

    def get_contour_mask(self, mask):
        """Returns the binary mask of the contour of an object.

        :param mask: Binary mask of an object.
        :return: Binary mask of the contour
        """
        if self.selem_inner is not None:
            inner_contour = np.logical_xor(mask, morph.binary_erosion(mask, self.selem_inner))
        else:
            inner_contour = np.zeros(mask.shape, bool)
        if self.selem_outer is not None:
            outer_contour = np.logical_and(np.logical_not(self.fg_mask), morph.binary_dilation(mask, self.selem_outer))
        else:
            outer_contour = np.zeros(mask.shape, bool)
        return np.logical_or(inner_contour, outer_contour)


# ---------------------------------------------------------------------------------------------------
# Vendored from tools/overlay_images/overlay_images.py (get_rgb8_copy and seg_contour, unchanged;
# the other methods and the label-text branch are not used by this module)
# Copyright 2022-2023 Biomedical Computer Vision Group, Heidelberg University.
# Distributed under the MIT license. See LICENSE.md in the module directory.
# ---------------------------------------------------------------------------------------------------
import giatools.io
import matplotlib.colors
import skimage
import skimage.io


def get_rgb8_copy(img):
    img = np.squeeze(img)
    assert img.ndim == 2 or (img.ndim == 3 and img.shape[-1] in (3, 4))
    if str(img.dtype).startswith('float'):
        img = np.round(img * 255).astype(np.uint8)
    elif img.dtype == np.uint16:
        img = (img // 256).astype(np.uint8)
    elif img.dtype != np.uint8:
        raise ValueError(f'unknown dtype: {img.dtype}')
    if img.ndim == 2:
        result = np.dstack([img] * 3).copy()
    else:
        result = img[:, :, :3].copy()
    assert result.dtype == np.uint8, result.dtype
    return result


def seg_contour(im1_fn, im2_fn, out_fn, linewidth, color='#ff0000'):
    img = giatools.io.imread(im1_fn)
    labels = giatools.io.imread(im2_fn)

    result = get_rgb8_copy(img)
    cp = ContourPaint(labels, linewidth, where='center')
    color_rgb = np.multiply(255, matplotlib.colors.to_rgb(color))

    for label in np.unique(labels):
        if label > 0:
            cc = (labels == label)
            bd = cp.get_contour_mask(cc)
            for i in range(3):
                result[:, :, i][bd] = color_rgb[i]

    skimage.io.imsave(out_fn, result)  # format of output is RGB8


# ---------------------------------------------------------------------------------------------------
# Task settings (GTN workflow): seg_contour, thickness 2, colour #ff0000
# ---------------------------------------------------------------------------------------------------
seg_contour('${clahe}', '${labels}', '${prefix}.png', linewidth=2, color='#ff0000')

with open('versions.yml', 'w') as fh:
    fh.write('"${task.process}":\\n')
    fh.write('    galaxy overlay_images: 0.0.4+galaxy4\\n')
    fh.write(f'    scikit-image: {skimage.__version__}\\n')
