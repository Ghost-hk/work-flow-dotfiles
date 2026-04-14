(function () {
    var countdownEl = document.getElementById("countdown");
    var ctaEl = document.getElementById("cta-text");
    var imageEl = document.getElementById("motivation-image");
    var imageContainer = document.getElementById("image-container");

    var fallbackCtas = [
        "Do 5 pushups",
        "Do 10 squats",
        "Stretch for 30 seconds",
        "Do 20 jumping jacks",
        "Hold a plank for 15 seconds",
    ];

    function pick(arr) {
        return arr[Math.floor(Math.random() * arr.length)];
    }

    // Load CTAs (from ctas.json if available, otherwise fallback)
    fetch("/ctas.json")
        .then(function (r) { return r.json(); })
        .then(function (ctas) {
            ctaEl.textContent = pick(ctas.length > 0 ? ctas : fallbackCtas);
        })
        .catch(function () {
            ctaEl.textContent = pick(fallbackCtas);
        });

    // Load random image
    fetch("/images.json")
        .then(function (r) { return r.json(); })
        .then(function (images) {
            if (images.length > 0) {
                imageEl.src = "/images/" + pick(images);
                imageEl.onerror = function () {
                    imageContainer.classList.add("hidden");
                };
            } else {
                imageContainer.classList.add("hidden");
            }
        })
        .catch(function () {
            imageContainer.classList.add("hidden");
        });

    // Load session end time and start countdown
    fetch("/session.json")
        .then(function (r) { return r.json(); })
        .then(function (data) {
            var endTime = data.end * 1000; // unix seconds to ms
            updateCountdown(endTime);
            setInterval(function () { updateCountdown(endTime); }, 1000);
        })
        .catch(function () {
            countdownEl.textContent = "BLOCKED";
        });

    function updateCountdown(endTime) {
        var remaining = Math.max(0, endTime - Date.now());

        if (remaining <= 0) {
            countdownEl.textContent = "BREAK TIME!";
            document.body.classList.add("break-time");
            document.querySelector(".message").textContent =
                "Go ahead, you earned it.";
            return;
        }

        var hours = Math.floor(remaining / 3600000);
        var mins = Math.floor((remaining % 3600000) / 60000);
        var secs = Math.floor((remaining % 60000) / 1000);

        if (hours > 0) {
            countdownEl.textContent =
                hours + ":" + pad(mins) + ":" + pad(secs);
        } else {
            countdownEl.textContent = mins + ":" + pad(secs);
        }
    }

    function pad(n) {
        return n < 10 ? "0" + n : "" + n;
    }
})();
