// Figure 7: 32-word banks for early stages, shift registers for depths <= 8.
// No RAM reset: an entire delay is filled before any output is marked valid.
module paper_delay #(parameter DEPTH=128)(
 input clk,clear,en, input [31:0] din, output [31:0] dout);
generate if (DEPTH<=8) begin: SMALL
 reg [31:0] data[0:DEPTH-1];
 integer i;
 always @(posedge clk) if(en && !clear) begin
  data[0]<=din;
  for(i=1;i<DEPTH;i=i+1) data[i]<=data[i-1];
 end
 assign dout=data[DEPTH-1];
end else begin: BANKED
 localparam AW=$clog2(DEPTH);
 localparam BANKS=(DEPTH+31)/32;
 reg [AW-1:0] ptr;
 wire [31:0] bank_q[0:BANKS-1];
 wire [4:0] row=ptr%32;
 always @(posedge clk) begin
  if(clear) ptr<=0;
  else if(en) ptr<=ptr+1'b1;
 end
 genvar b;
 for(b=0;b<BANKS;b=b+1) begin: BANK
  (* ram_style="distributed" *) reg [31:0] data[0:31];
  always @(posedge clk) if(en && !clear && ptr/32==b) data[row]<=din;
  assign bank_q[b]=data[row];
 end
 assign dout=bank_q[ptr/32];
end endgenerate
endmodule
