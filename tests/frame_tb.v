`timescale 1ns/1ps
module frame_tb;
reg clk=0, rst_n=0, valid_in=0;
reg [31:0] d0=0,d1=0,d2=0,d3=0;
wire [31:0] q0,q1,q2,q3;
wire valid_out,ready_in;
MDF_top dut(.clk(clk),.rst_n(rst_n),.valid_in(valid_in),
 .din0_in(d0),.din1_in(d1),.din2_in(d2),.din3_in(d3),
 .dout1(q0),.dout2(q1),.dout3(q2),.dout4(q3),
 .valid_out(valid_out),.ready_in(ready_in));
always #5 clk=~clk;
reg [31:0] samples[0:8191];
integer f,i,j,out_count=0,fd;
initial begin
 $readmemh("inputs.mem",samples);
 fd=$fopen("actual.hex","w");
 repeat(3) @(negedge clk);
 rst_n=1;
 for(f=0;f<8;f=f+1) begin
  for(i=0;i<256;i=i+1) begin
   @(negedge clk);
   while(!ready_in) @(negedge clk);
   // Identical data with deterministic gaps on alternate frames.
   if(f%2 && i%7==3) begin
    valid_in=0;
    repeat(2) @(negedge clk);
   end
   valid_in=1;
   d0=samples[f*1024+i*4]; d1=samples[f*1024+i*4+1];
   d2=samples[f*1024+i*4+2]; d3=samples[f*1024+i*4+3];
  end
  @(negedge clk); valid_in=0;
  wait(out_count==(f+1)*1024);
 end
 repeat(20) @(negedge clk);
 if(out_count!=8192) $fatal(1,"Wrong output count %0d",out_count);
 $fclose(fd);
 $display("PASS: 8 frames without reset, 8192 output samples");
 $finish;
end
always @(posedge clk) if(rst_n && valid_out) begin
 if ((^{q0,q1,q2,q3}) === 1'bx) $fatal(1,"Unknown output");
 $fdisplay(fd,"%08h\n%08h\n%08h\n%08h",q0,q1,q2,q3);
 out_count=out_count+4;
 if(out_count>8192) $fatal(1,"Extra outputs");
end
initial begin #500000; $fatal(1,"FFT timeout"); end
endmodule
