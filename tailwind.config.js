/** @type {import('tailwindcss').Config} */
module.exports = {
  content: ["./src/**/*.elm"],
  theme: {
    extend: {
      fontFamily: {
        sans: ["var(--font-ui)"],
        mono: ["var(--font-ui)"],
        prose: ["var(--font-prose)"],
      },
      fontSize: {
        xs: ["0.78rem", { lineHeight: "1.15rem" }],
        sm: ["0.85rem", { lineHeight: "1.25rem" }],
        base: ["0.9375rem", { lineHeight: "1.35rem" }],
        lg: ["1.05rem", { lineHeight: "1.4rem" }],
        xl: ["1.15rem", { lineHeight: "1.5rem" }],
        "2xl": ["1.3rem", { lineHeight: "1.65rem" }],
      },
    },
  },
  plugins: [],
}

