import "./globals.css";
export const metadata = {
  title: "SoundShare: Listen with me",
  description: "Experimental open-source apps for sharing audio with more than one listener, on macOS and Android.",
  icons: { icon: "/logo.svg" },
};
export default function Layout({ children }) {
  return <html lang="en" suppressHydrationWarning><body>{children}</body></html>;
}
