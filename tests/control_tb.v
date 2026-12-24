`timescale 1ns/1ps
module control_tb;
reg clk=0,rst_n=0,start=0,vi=0;
reg [15:0] frames=0;
wire ready,busy,done,vo,last;
wire [31:0] q0,q1,q2,q3;
wire [15:0] frame;
wire [3:0] bin;
integer count=0,i;
paper_fft_top #(.N(16)) dut(clk,rst_n,start,frames,vi,
 32'd0,32'd0,32'd0,32'd0,ready,busy,done,vo,q0,q1,q2,q3,frame,bin,last);
always #5 clk=~clk;
always @(posedge clk) if(vo) begin
 if({q0,q1,q2,q3}!==128'd0) $fatal(1,"Zero frame mismatch");
 count=count+4;
end
initial begin
 repeat(3) @(negedge clk); rst_n=1;
 start=1;
 @(negedge clk); start=0;
 if(!done || busy || vo) $fatal(1,"Zero-length burst failed");
 frames=1; start=1;
 @(negedge clk); start=0; vi=1;
 repeat(2) @(negedge clk);
 // Abort a partially filled frame, then reuse unreset RAM safely.
 rst_n=0; vi=0;
 repeat(2) @(negedge clk);
 if(busy || vo) $fatal(1,"Reset did not abort");
 rst_n=1; start=1;
 @(negedge clk); start=0; vi=1;
 for(i=0;i<4;i=i+1) begin
  if(!ready) $fatal(1,"Input not ready");
  // A new start while busy must not alter the active burst.
  start=(i==1); frames=0;
  @(negedge clk);
 end
 start=0; vi=0;
 wait(done); @(negedge clk);
 if(count!=16 || busy) $fatal(1,"Single frame failed %0d",count);
 repeat(4) @(negedge clk);
 if(vo) $fatal(1,"Unexpected trailing output");
 $display("PASS zero-length burst, reset abort, start while busy, single zero frame");
 $finish;
end
initial begin #20000; $fatal(1,"Control timeout"); end
endmodule
