// Complex posit(16,es=1), packed {real,imaginary}; no fixed-point reinterpretation.
module paper_cmul(input [31:0] a,b, output [31:0] q);
wire [31:0] product;
posit_complex_mul m(a[31:16],b[31:16],a[15:0],b[15:0],product[31:16],product[15:0]);
// Unity is an exact identity and need not traverse the arithmetic datapath.
assign q = b==32'h40000000 ? a : product;
endmodule

module paper_bf(input [31:0] a,b, output [31:0] sum,diff);
posit_complex_add uadd(a[31:16],b[31:16],a[15:0],b[15:0],sum[31:16],sum[15:0]);
posit_complex_sub usub(a[31:16],b[31:16],a[15:0],b[15:0],diff[31:16],diff[15:0]);
endmodule
