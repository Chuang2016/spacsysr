## Calibration / validation demo for the soil O2 module -------------------
## 1) O2 validation: measured moisture + modelled respiration -> O2 profile
## 2) N2O calibration: grid search o2_k_denit x n2o_ratio_max
library(spacsysr)
metrics <- function(sim, obs) {
  ok <- !is.na(sim) & !is.na(obs); sim <- sim[ok]; obs <- obs[ok]
  c(n = length(obs), RMSE = sqrt(mean((sim - obs)^2)),
    PBIAS = 100 * sum(sim - obs) / sum(obs),
    R2 = suppressWarnings(cor(sim, obs)^2),
    NSE = 1 - sum((obs - sim)^2) / sum((obs - mean(obs))^2))
}
ext <- system.file("extdata", package = "spacsysr")
weather <- read.csv(file.path(ext, "upland_weather.csv"))
weather$date <- as.Date(weather$date)
obs <- read.csv(file.path(ext, "upland_o2_obs.csv"))
obs$date <- as.Date(obs$date)
soil <- soil_init(depth_mm = c(200, 300, 500), fc = c(0.30, 0.29, 0.28),
                  wp = c(0.12, 0.11, 0.105), sat = c(0.45, 0.45, 0.44),
                  soc = c(1500, 800, 400), nh4_init = 0.5, no3_init = 1.0)
fert <- data.frame(date = as.Date(c("2026-05-28", "2026-07-01")),
                   nh4_add = c(9, 7), no3_add = c(0, 0))
mz <- crop_default_params("maize")
w <- weather_complete(weather, lat_deg = 32, t_base = 8)

## --- 1) O2 validation -------------------------------------------------
## Drive the profile with MEASURED moisture + respiration from the
## lite run. Raw lite respiration is too low here (its C pools give
## ~1.5 g C m-2 d-1 vs ~5-10 in a warm cropped soil), so the profile
## is biased high, worst at depth. One respiration multiplier, fitted
## on the O2 data, repairs most of it -- the tutorial discusses why
## (calibrate respiration against measured soil CO2 efflux when
## available; the multiplier is the fallback).
base <- spacsys_lite_run(w, soil, crop = mz, n_inputs = fert, lat_deg = 32)
soc_w <- c(0.55, 0.30, 0.15)
theta_obs <- as.matrix(obs[, c("theta_10", "theta_20", "theta_30")])
o2_obs <- as.matrix(obs[, c("o2_10", "o2_20", "o2_30")])
o2_drive <- function(mult) t(sapply(seq_len(nrow(obs)), function(d)
  soil_o2_profile(theta_obs[d, ], c(0.45, 0.45, 0.44),
                  c(200, 300, 500), base$co2_c[d] * soc_w * mult,
                  t_soil = obs$tsoil_10[d])))
o2_raw <- o2_drive(1)
cat("O2 validation, raw respiration (mult = 1):\n")
for (j in 1:3) print(round(metrics(o2_raw[, j], o2_obs[, j]), 3))
mults <- seq(0.5, 6, by = 0.25)
rms <- sapply(mults, function(m) sqrt(mean((o2_drive(m) - o2_obs)^2)))
mult_best <- mults[which.min(rms)]
o2_sim <- o2_drive(mult_best)
cat("respiration multiplier fitted:", mult_best,
    "| overall O2 RMSE:", round(min(rms), 2), "\n")
cat("O2 validation, scaled respiration:\n")
for (j in 1:3) print(round(metrics(o2_sim[, j], o2_obs[, j]), 3))

## --- 2) N2O calibration ----------------------------------------------
run_o2 <- function(k_denit, ratio_max) {
  p <- spacsys_default_params()
  p$use_o2_module <- TRUE
  p$o2_k_denit <- k_denit; p$n2o_ratio_max <- ratio_max; p$o2_k_ratio <- 2.0
  spacsys_lite_run(w, soil, crop = mz, params = p,
                   n_inputs = fert, lat_deg = 32)$n2o * 1000
}
obs_n2o <- obs$n2o_mgN_m2_d
def <- run_o2(2.0, 0.6)   # package defaults
cat("N2O default params:  ", round(metrics(def, obs_n2o), 3), "\n")
grid <- expand.grid(k = seq(0.6, 3.0, by = 0.3), r = seq(0.3, 0.7, by = 0.05))
grid$rmse <- mapply(function(k, r) metrics(run_o2(k, r), obs_n2o)[["RMSE"]],
                    grid$k, grid$r)
best <- grid[which.min(grid$rmse), ]
cat("grid best: k =", best$k, " ratio_max =", best$r,
    " (truth: 1.2 / 0.5)\n")
cal <- run_o2(best$k, best$r)
cat("N2O calibrated:      ", round(metrics(cal, obs_n2o), 3), "\n")
cat("season totals kg/ha: default", round(sum(def) / 100, 2),
    "| calibrated", round(sum(cal) / 100, 2), "\n")

## --- 3) figures --------------------------------------------------------
dir.create("figure", showWarnings = FALSE)
png("figure/o2_profile_compare.png", width = 1000, height = 620, res = 120)
par(mfrow = c(1, 3))
for (j in 1:3) {
  plot(obs$date, o2_obs[, j], pch = 19, col = "firebrick", ylim = c(0, 21),
       xlab = "date", ylab = "O2 %", main = paste0("depth ", j))
  lines(obs$date, o2_sim[, j], col = "steelblue", lwd = 2)
}
dev.off()
png("figure/o2_n2o_compare.png", width = 1000, height = 420, res = 120)
plot(obs$date, def, type = "l", lty = 2, col = "grey50",
     xlab = "date", ylab = "N2O mg N m-2 d-1", main = "N2O: default vs calibrated vs observed")
lines(obs$date, cal, col = "steelblue", lwd = 2)
points(obs$date, obs_n2o, pch = 19, col = "firebrick")
legend("topright", c("default", "calibrated", "observed"),
       col = c("grey50", "steelblue", "firebrick"),
       lty = c(2, 1, NA), pch = c(NA, NA, 19), bty = "n")
dev.off()
png("figure/o2_n2o_1to1.png", width = 1000, height = 420, res = 120)
par(mfrow = c(1, 2))
rg <- range(c(o2_sim, o2_obs), na.rm = TRUE)
plot(as.vector(o2_obs), as.vector(o2_sim), pch = 19, col = "steelblue",
     xlim = rg, ylim = rg, xlab = "observed O2 %", ylab = "simulated O2 %",
     main = "O2 1:1 (all depths)")
abline(0, 1, lty = 2)
ok <- !is.na(obs_n2o)
rg2 <- range(c(cal[ok], obs_n2o[ok]))
plot(obs_n2o[ok], cal[ok], pch = 19, col = "steelblue",
     xlim = rg2, ylim = rg2, xlab = "observed N2O", ylab = "simulated N2O",
     main = "N2O 1:1 (calibrated)")
abline(0, 1, lty = 2)
dev.off()
cat("figures written\n")
