// wrangler bundles *.bin as an ArrayBuffer (its default "Data" module rule).
declare module "*.bin" {
  const data: ArrayBuffer;
  export default data;
}
