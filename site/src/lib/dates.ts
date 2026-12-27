/** A saved time as its day: 27 Dec 2026. */
export const day = (time: string) => new Date(time).toLocaleDateString("en-GB", { dateStyle: "medium", timeZone: "UTC" });
