import { version as releaseVersion } from "./version";

export { releaseVersion };

const tag = `v${releaseVersion}`;
const repo = "https://github.com/dbrrt/zurl";
export const releases = `${repo}/releases`;
const prefix = `${releases}/download/${tag}`;

export interface Archive {
  label: string;
  file: string;
  href: string;
}

export interface Platform {
  name: string;
  archives: Archive[];
}

function archive(label: string, file: string): Archive {
  return { label, file, href: `${prefix}/${file}` };
}

export const platforms: Platform[] = [
  {
    name: "macOS",
    archives: [
      archive("Apple Silicon", `zurl-${releaseVersion}-aarch64-macos.tar.gz`),
      archive("Intel", `zurl-${releaseVersion}-x86_64-macos.tar.gz`),
    ],
  },
  {
    name: "Linux",
    archives: [
      archive("x86_64", `zurl-${releaseVersion}-x86_64-linux.tar.gz`),
      archive("ARM64", `zurl-${releaseVersion}-aarch64-linux.tar.gz`),
    ],
  },
  {
    name: "Windows",
    archives: [
      archive("x86_64", `zurl-${releaseVersion}-x86_64-windows.zip`),
      archive("ARM64", `zurl-${releaseVersion}-aarch64-windows.zip`),
    ],
  },
];

export const checksums = `${prefix}/SHA256SUMS`;
