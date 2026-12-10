/*
 * Copyright (c) 2024 Renaldas Zioma
 * based on the VGA examples by Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 *
 * Sunset over a mountain landscape. Kept small: only shifts, XORs, adders and
 * comparators - no multipliers, dividers or lookup tables.
 *
 *   - dithered sunset sky, stars, big striped sun sinking behind the peaks
 *   - two drifting cloud streaks
 *   - three parallax ridge lines (far peaks, mid hills, near ground), each
 *     built from a few triangle waves, with sunlit rims on the far ranges
 *   - ui_in[1:0] rotates the colour channels (0 = sunset, 1..3 = alien worlds)
 */

`default_nettype none

module tt_um_NandhithaShree_sunset(
  input  wire [7:0] ui_in,    // Dedicated inputs
  output wire [7:0] uo_out,   // Dedicated outputs
  input  wire [7:0] uio_in,   // IOs: Input path
  output wire [7:0] uio_out,  // IOs: Output path
  output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
  input  wire       ena,      // always 1 when the design is powered, so you can ignore it
  input  wire       clk,      // clock
  input  wire       rst_n     // reset_n - low to reset
);

  // VGA signals
  wire hsync;
  wire vsync;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  hvsync_generator hvsync_gen(
    .clk(clk),
    .reset(~rst_n),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x),
    .vpos(pix_y)
  );

  // increase counter every frame (vsync happens once per frame)
  reg [12:0] counter;
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) counter <= 0;
    else        counter <= counter + 1;
  end

  wire dith = pix_x[0] ^ pix_y[0];

  // ---------------------------------------------------------------------------
  // Sky: 8 bands of 32 px (y < 256) with dithered blends
  // ---------------------------------------------------------------------------
  function [5:0] sky_pal(input [2:0] i);   // {R,G,B}
    case (i)
      3'd0: sky_pal = 6'b00_00_10;  // navy
      3'd1: sky_pal = 6'b01_00_10;  // dark purple
      3'd2: sky_pal = 6'b10_00_11;  // violet
      3'd3: sky_pal = 6'b11_00_11;  // magenta
      3'd4: sky_pal = 6'b11_00_10;  // hot pink
      3'd5: sky_pal = 6'b11_01_10;  // coral
      3'd6: sky_pal = 6'b11_10_01;  // peach
      default: sky_pal = 6'b11_11_01;  // golden glow
    endcase
  endfunction

  wire [2:0] sb  = pix_y[7:5];
  wire [2:0] sbn = (sb == 3'd7) ? 3'd7 : sb + 3'd1;
  wire [2:0] frac = pix_y[4:2];
  wire use_next = (frac == 3'd7) |
                  ((frac == 3'd6) & dith) |
                  ((frac == 3'd5) & pix_x[0] & pix_y[0]);
  wire [5:0] sky_color = sky_pal(use_next ? sbn : sb);

  // stars in the dark upper sky (cheap hash, one row in eight)
  wire star = ~pix_y[7] & (pix_y[2:0] == 3'b011) &
              ((pix_x[7:0] ^ {pix_y[3:0], pix_y[7:4]}) == 8'hA5);

  // ---------------------------------------------------------------------------
  // Sun: centre (320, 256), radius ~112. distance = max + 3/8 min, with the
  // threshold adjusted by the ratio mn/mx so the disc is nearly round.
  // Horizontal gaps get wider towards the horizon (classic retro sun).
  // ---------------------------------------------------------------------------
  wire [9:0] dxs = pix_x - 10'd320;
  wire [8:0] axx = dxs[9] ? (~dxs[8:0] + 9'd1) : dxs[8:0];
  wire [8:0] dya = 9'd256 - pix_y[8:0];               // height above horizon
  wire [8:0] smx = (axx > dya) ? axx : dya;
  wire [8:0] smn = (axx > dya) ? dya : axx;
  wire [9:0] sdist = {1'b0, smx} + {3'b0, smn[8:2]} + {4'b0, smn[8:3]};
  wire [11:0] mn8  = {smn, 3'b0};
  wire [10:0] mn2  = {smn, 1'b0};
  wire [10:0] mx34 = {2'b0, smx} - {4'b0, smx[8:2]};   // 3/4 mx
  wire [11:0] mx78 = {smx, 3'b0} - {3'b0, smx};        // 7 mx (vs 8 mn)
  wire [9:0] sun_r = (mn8 < {3'b0, smx})   ? 10'd114 :
                     (mn2 < {2'b0, smx})   ? 10'd119 :
                     ({1'b0, smn} < mx34)  ? 10'd117 :
                     (mn8 < mx78)          ? 10'd113 : 10'd110;
  wire sun_in  = (sdist < sun_r);
  wire sun_gap = (dya[8:6] == 3'b000) & (dya[3:0] < (4'd8 - {1'b0, dya[5:4], 1'b0}));

  reg [5:0] sun_color;
  always @* begin
    case (dya[6:4])
      3'd0:    sun_color = 6'b11_00_10;  // magenta
      3'd1:    sun_color = 6'b11_01_10;
      3'd2:    sun_color = 6'b11_01_01;
      3'd3:    sun_color = 6'b11_10_01;
      3'd4:    sun_color = 6'b11_10_00;  // orange
      3'd5:    sun_color = 6'b11_11_00;  // yellow
      default: sun_color = 6'b11_11_01;
    endcase
  end

  // ---------------------------------------------------------------------------
  // Cloud streaks: flat-bottomed, lumpy-topped, two parallax layers
  // ---------------------------------------------------------------------------
  wire [9:0] xa = pix_x + counter[10:1];
  wire [3:0] ta = xa[8] ? ~xa[7:4] : xa[7:4];            // 0..15
  wire [3:0] ha = (ta > 4'd5) ? (ta - 4'd5) : 4'd0;      // 0..10
  wire [9:0] da = 10'd206 - pix_y;
  wire cloud_a = (pix_y <= 10'd206) & ({6'b0, ha} > da);

  wire [9:0] xb = pix_x + counter[11:2] + 10'd300;
  wire [3:0] tb = xb[7] ? ~xb[6:3] : xb[6:3];            // 0..15
  wire [3:0] hb = (tb > 4'd8) ? (tb - 4'd8) : 4'd0;      // 0..7
  wire [9:0] db = 10'd238 - pix_y;
  wire cloud_b = (pix_y <= 10'd238) & ({6'b0, hb} > db);

  // ---------------------------------------------------------------------------
  // Landscape: three ridge lines. Each ridge top is  base - h(x)  where h is a
  // sum of triangle waves; a pixel is "inside" when  y + h >= base.
  // Farther ranges scroll slower (parallax).
  // ---------------------------------------------------------------------------
  // far peaks: base 256 (the horizon), up to ~41 px tall
  wire [9:0] xf  = pix_x + counter[12:3] + 10'd90;
  wire [4:0] af1 = xf[7] ? ~xf[6:2] : xf[6:2];            // period 256
  wire [3:0] af2 = xf[8] ? ~xf[7:4] : xf[7:4];            // period 512
  wire [1:0] bf  = xf[4] ? ~xf[3:2] : xf[3:2];            // jagged detail
  wire [5:0] hf  = {1'b0, af1} + {3'b0, af2[3:1]} + {4'b0, bf};
  wire [10:0] tf = {1'b0, pix_y} + {5'b0, hf};
  wire in_far  = (tf[10:8] != 3'b000);                    // y + h >= 256
  wire rim_far = (tf[10:1] == 10'd128);                   // top 2 px are sunlit

  // mid hills: base 306, up to ~45 px tall
  wire [9:0] xm  = pix_x + counter[11:2] + 10'd400;
  wire [4:0] am1 = xm[8] ? ~xm[7:3] : xm[7:3];
  wire [3:0] am2 = xm[7] ? ~xm[6:3] : xm[6:3];
  wire [2:0] bm  = xm[5] ? ~xm[4:2] : xm[4:2];
  wire [5:0] hm  = {1'b0, am1} + {3'b0, am2[3:1]} + {3'b0, bm};
  wire [10:0] tm = {1'b0, pix_y} + {5'b0, hm};
  wire in_mid  = (tm >= 11'd306);
  wire rim_mid = (tm[10:1] == 10'd153);

  // near ground: base 410, rolling, up to ~38 px tall
  wire [9:0] xn  = pix_x + counter[10:1] + 10'd700;
  wire [4:0] an  = xn[9] ? ~xn[8:4] : xn[8:4];
  wire [3:0] cn  = xn[6] ? ~xn[5:2] : xn[5:2];
  wire [5:0] hn  = {1'b0, an} + {3'b0, cn[3:1]};
  wire [10:0] tn = {1'b0, pix_y} + {5'b0, hn};
  wire in_near = (tn >= 11'd410);

  // ---------------------------------------------------------------------------
  // Compose, front to back
  // ---------------------------------------------------------------------------
  wire [5:0] rgb_raw =
      in_near  ? 6'b00_00_01 :
      in_mid   ? (rim_mid ? 6'b10_00_11 : 6'b01_00_10) :
      in_far   ? (rim_far ? 6'b11_01_10 : 6'b10_00_10) :
      cloud_a  ? 6'b10_00_10 :
      cloud_b  ? 6'b11_00_10 :
      (sun_in & ~sun_gap) ? sun_color :
      star     ? 6'b11_11_11 : sky_color;

  // ui_in[1:0] rotates the colour channels
  reg [5:0] rgb;
  always @* begin
    case (ui_in[1:0])
      2'd0:    rgb = rgb_raw;
      2'd1:    rgb = {rgb_raw[3:0], rgb_raw[5:4]};
      2'd2:    rgb = {rgb_raw[1:0], rgb_raw[5:2]};
      default: rgb = {rgb_raw[1:0], rgb_raw[3:2], rgb_raw[5:4]};
    endcase
  end

  wire [1:0] R = video_active ? rgb[5:4] : 2'b00;
  wire [1:0] G = video_active ? rgb[3:2] : 2'b00;
  wire [1:0] B = video_active ? rgb[1:0] : 2'b00;

  // TinyVGA PMOD
  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

  // Unused outputs assigned to 0.
  assign uio_out = 0;
  assign uio_oe  = 0;

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in[7:2], uio_in};

endmodule
