<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

The project generates an animated sunset landscape using VGA output, featuring a dithered sky, stars, a striped sun, moving clouds and three layers of mountains. A frame counter moves the landscape layers at different speeds to create a parallax effect. The design uses simple arithmetic and combinational logic without multipliers or dividers.

## How to test

Connect a TinyVGA PMOD to a VGA-compatible monitor and reset the design. Observe the animated sunset landscape and the movement of the clouds and mountains. Toggle `ui_in[1:0]` between `00`, `01`, `10` and `11` to switch between four different colour schemes.

## External hardware

List external hardware used in your project (e.g. PMOD, LED display, etc), if any
