const repository = process.env.SOUNDSHARE_REPOSITORY_URL?.trim().replace(/\/+$/, "")
  || "https://github.com/Logoutbye/soundshare";
const releaseAsset = (filename) => `${repository}/releases/latest/download/${filename}`;

export const config = {
  email: "muhammadbilal03478@gmail.com",
  github: repository,
  mac: process.env.SOUNDSHARE_MAC_DOWNLOAD_URL || releaseAsset("SoundShare-macOS-arm64.dmg"),
  android: process.env.SOUNDSHARE_ANDROID_DOWNLOAD_URL || releaseAsset("SoundShare-Android.apk"),
};
export const mail = (subject, body = "") => {
  const address = `mailto:${config.email}?subject=${encodeURIComponent(subject)}`;
  return body ? `${address}&body=${encodeURIComponent(body)}` : address;
};

export const link = {
  mac: config.mac,
  android: config.android,
  github: config.github,
};
// Add a line here each time something new is tested.
export const tested = [
  { system: "Computers", items: ["Macs with Apple silicon (M series)"] },
  { system: "Phones", items: ["Redmi Note 9S (Android 12)"] },
  { system: "Headphones", items: ["Apple AirPods", "Ronin earbuds", "Audionic earbuds", "Local brand earbuds", "Wired headphones"] },
];
