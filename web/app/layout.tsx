import type { Metadata, Viewport } from "next";
import type { ReactNode } from "react";
// The fonts are served by this site: no request to Google, and they work behind the content policy.
import "@fontsource/barlow/latin-300.css";
import "@fontsource/barlow/latin-400.css";
import "@fontsource/barlow/latin-500.css";
import "@fontsource/barlow/latin-600.css";
import "@fontsource/bebas-neue/latin-400.css";
import "@fontsource/share-tech-mono/latin-400.css";
import Providers from "./providers";
import "./globals.css";

export const metadata: Metadata = {
  title: { default: "Heisenberg OS", template: "%s | Heisenberg OS" },
  description: "Cook it. Clean it. Stay ahead of the DEA.",
};

export const viewport: Viewport = {
  themeColor: "#060606",
  colorScheme: "dark",
};

export default function RootLayout({ children }: { children: ReactNode }) {
  return (
    <html lang="en">
      <body suppressHydrationWarning={true}>
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
