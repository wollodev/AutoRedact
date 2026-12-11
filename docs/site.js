// The website's two small extras. Without this script the page still works: the download button
// then leads to the release page on GitHub and shows no version number.
(function () {
    "use strict";

    var repository = "wollodev/AutoRedact";

    // The marked words of the introduction are black bars until the pointer is over them, which the
    // stylesheet does alone. A touch screen has no pointer to hover with: there the words start out
    // blacked out from here, and a tap on the text shows or hides them.
    var lede = document.querySelector(".lede");
    if (lede && window.matchMedia && !window.matchMedia("(hover: hover)").matches) {
        lede.classList.add("redacted");
        lede.addEventListener("click", function () {
            lede.classList.toggle("redacted");
        });
    }

    // Point the download button straight at the disk image of the latest release and show its version.
    var link = document.getElementById("download");
    var version = document.getElementById("version");
    if (!link || !version || !window.fetch) { return; }

    fetch("https://api.github.com/repos/" + repository + "/releases/latest", {
        headers: { Accept: "application/vnd.github+json" }
    })
        .then(function (response) {
            if (!response.ok) { throw new Error("GitHub answered " + response.status); }
            return response.json();
        })
        .then(function (release) {
            var image = (release.assets || []).filter(function (asset) {
                return /^AutoRedact-[0-9.]+\.dmg$/.test(asset.name);
            })[0];
            // Only a download from this repository's releases is ever put on the button.
            var expected = "https://github.com/" + repository + "/releases/download/";
            if (!image || String(image.browser_download_url).indexOf(expected) !== 0) { return; }

            link.href = image.browser_download_url;
            version.textContent = String(release.tag_name).replace(/^v/, "");
        })
        .catch(function () {
            // No network or GitHub's request limit reached: the button keeps its link to the release page.
        });
})();
