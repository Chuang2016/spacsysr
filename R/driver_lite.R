## Lite integrated driver: water + C/N + crop --------------------------------------
## Daily-step coupling of the simplified modules:
##   weather -> PET -> soil water -> decomposition/mineralisation ->
##   nitrification -> plant N uptake -> denitrification/gases ->
##   crop growth (water & N stressed) -> litter return.
## Minimal inputs: daily Tmax/Tmin/precip, layered soil properties,
## initial C/N pools. See README for the input recipe.

#' Build a layered soil table from minimal inputs
#'
#' Helper that assembles the \code{soil} data.frame required by
#' \code{\link{spacsys_lite_run}} from per-layer (or scalar) properties.
#' Soil organic carbon is split into litter and humus pools via
#' \code{litter_frac}.
#'
#' @param depth_mm layer thicknesses (mm).
#' @param fc,wp,sat field capacity, wilting point, saturation
#'   (volumetric fractions); scalars are recycled to all layers.
#' @param bulk_density bulk density (g cm-3); scalar or per layer.
#' @param ph soil pH; scalar or per layer.
#' @param soc soil organic carbon (g C m-2); scalar or per layer.
#' @param litter_frac fraction of SOC initialised as litter (default 0.05).
#' @param nh4_init,no3_init initial mineral N (g N m-2); scalar or per layer.
#' @param theta_init initial water content (fraction); defaults to the
#'   midpoint of wilting point and field capacity.
#' @param ch4_init initial soil CH4 concentration (g CH4 m-3 soil);
#'   default 0.
#' @return A soil data.frame with one row per layer.
#' @export
soil_init <- function(depth_mm, fc = 0.30, wp = 0.12, sat = 0.45,
                     bulk_density = 1.35, ph = 6.5, soc = 3000,
                     litter_frac = 0.05, nh4_init = 1, no3_init = 3,
                     theta_init = NULL, ch4_init = 0) {
  n <- length(depth_mm)
  rep_len <- function(x) rep_len_inner(x, n)
  rep_len_inner <- function(x, n) rep(x, length.out = n)
  if (is.null(theta_init)) theta_init <- (rep_len(fc) + rep_len(wp)) / 2
  data.frame(
    depth_mm = depth_mm,
    fc = rep_len(fc), wp = rep_len(wp), sat = rep_len(sat),
    bulk_density = rep_len(bulk_density), ph = rep_len(ph),
    theta_init = rep_len(theta_init),
    c_litter = rep_len(soc) * litter_frac,
    c_humus = rep_len(soc) * (1 - litter_frac),
    nh4 = rep_len(nh4_init), no3 = rep_len(no3_init),
    ch4_con = rep_len(ch4_init)
  )
}

#' Root-zone weighting for N uptake
#'
#' Exponential root distribution weights per layer, normalised over
#' layers within the current rooting depth.
#'
#' @param zmid_mm layer mid-point depths (mm).
#' @param root_depth_mm current rooting depth (mm).
#' @return Normalised weights summing to 1 (0 for layers below roots).
#' @export
root_weights <- function(zmid_mm, root_depth_mm) {
  w <- ifelse(zmid_mm <= root_depth_mm,
              exp(-3 * zmid_mm / root_depth_mm), 0)
  if (sum(w) == 0) w[1] <- 1
  w / sum(w)
}

#' Simplified daily SPACSYS-lite driver
#'
#' Couples, at a daily step over layered soil: Hargreaves/Priestley-Taylor
#' PET (see \code{\link{weather_complete}}), tipping-bucket soil water
#' (\code{\link{soil_water_step}}), two-pool decomposition with C:N
#' stoichiometric mineralisation, simplified nitrification and
#' denitrification (\code{\link{soilcn_lite_step}}), demand-driven plant N
#' uptake, and RUE-based crop growth limited by temperature, water and
#' nitrogen (\code{\link{plant_growth_step}}). Senesced leaf returns to
#' the top-layer litter pool.
#'
#' This is a deliberately simplified research/teaching scaffold with
#' few parameters -- not a full SPACSYS port.
#'
#' @param weather data.frame with \code{date} (Date), \code{tmax},
#'   \code{tmin} (deg C), \code{precip} (mm d-1); optional \code{rad}
#'   (MJ m-2 d-1), \code{sunshine} (h d-1, converted to radiation via
#'   Angstrom-Prescott, FAO56), \code{pet} (mm d-1), \code{irrig}
#'   (mm d-1, added to precipitation). Radiation priority: measured
#'   \code{rad} > \code{sunshine}-derived > Hargreaves temperature
#'   estimate (see \code{\link{weather_complete}}).
#' @param soil data.frame, one row per layer (see
#'   \code{\link{soil_init}}), with \code{depth_mm}, \code{fc},
#'   \code{wp}, \code{sat}, \code{bulk_density}, \code{ph},
#'   \code{theta_init}, \code{c_litter}, \code{c_humus} (g C m-2),
#'   \code{nh4}, \code{no3} (g N m-2).
#' @param crop crop parameter list from
#'   \code{\link{crop_default_params}}.
#' @param params parameter list from
#'   \code{\link{spacsys_default_params}}.
#' @param n_inputs optional data.frame with \code{date} and any of
#'   \code{nh4_add}, \code{no3_add} (g N m-2, applied to the top layer).
#' @param lat_deg latitude (decimal degrees, +N), used for PET and
#'   thermal time when weather is incomplete.
#' @param ponding ponded-water module switch: \code{FALSE} (default,
#'   upland behaviour) or \code{TRUE} / a named list of arguments to
#'   \code{\link{pond_water_step}} and \code{\link{pond_gas_step}}
#'   (\code{bund_mm}, \code{k_perc}, \code{k_evap}, \code{k_oxw},
#'   \code{k_transfer}, plus \code{target_mm}: when set, auto-irrigate
#'   each day to maintain that ponded depth, mimicking paddy water
#'   management). When enabled, rainfall + irrigation pond on
#'   the surface, infiltrate, evaporate and overflow the bund
#'   (new output column \code{pond_mm}); diffusive soil CH4/N2O are
#'   routed through the ponded water
#'   (\code{\link{pond_gas_step}}) instead of directly to the air.
#' @param sowing_dates optional Date vector of annual sowing /
#'   transplanting dates. On each date the crop state is reset via
#'   \code{\link{plant_init}} (phenology, biomass, LAI, root depth)
#'   while soil C/N/water pools carry over across years; a fraction
#'   \code{params$residue_return_frac} (default 0.3) of the standing
#'   biomass carbon returns to the top-layer litter pool. Without
#'   this, a multi-year run matures once and never regrows.
#'   Methane parameters are read from \code{params}:
#'   \code{ch4_vr_max}, \code{ch4_vs_max}, \code{ch4_kr},
#'   \code{ch4_ks}, \code{ch4_ko2}, \code{ch4_eta_inhib},
#'   \code{ch4_f_ch4_co2}, \code{ch4_k_diff}, \code{ch4_o2_rol_rate}
#'   (defaults match \code{\link{ch4_lite_step}}).
#' @return A data.frame with one row per day: \code{date},
#'   \code{dindex}, \code{lai}, \code{w_leaf}, \code{w_stem},
#'   \code{w_root}, \code{w_grain} (g DM m-2), \code{growth} (g m-2 d-1),
#'   \code{n_uptake} (g N m-2 d-1), stress factors \code{f_t},
#'   \code{f_w}, \code{f_n}, \code{pet}, \code{aet} (mm d-1),
#'   \code{swc_root} (root-zone mean water fraction), \code{drainage},
#'   \code{runoff} (mm d-1: infiltration-excess above
#'   \code{params$infil_cap_mm} + saturation-excess; in paddy mode the
#'   bund-overflow component), \code{n2o}, \code{no} (g N m-2 d-1),
#'   \code{n_leached}, \code{n_runoff}, \code{n_mineralised}, \code{n_nitrified},
#'   \code{n_denitrified} (g N m-2 d-1), \code{co2_c} (g C m-2 d-1,
#'   heterotrophic), \code{ch4} (g CH4 m-2 d-1), \code{co2_auto_c}
#'   (autotrophic, g C m-2 d-1), \code{co2_total_c} (g C m-2 d-1),
#'   \code{pond_mm} (ponded water depth, mm; 0 unless \code{ponding}),
#'   \code{o2_top}, \code{o2_root} (soil O2 \% in the top layer and
#'   root-zone mean; these two columns are present only when
#'   \code{params$use_o2_module = TRUE}, see
#'   \code{\link{soil_o2_profile}}).
#'   Soil CH4 follows manual eq. 210-215 via \code{\link{ch4_lite_step}};
#'   autotrophic CO2 via \code{\link{co2_autotrophic}}.
#' @export
spacsys_lite_run <- function(weather, soil, crop = crop_default_params(),
                             params = spacsys_default_params(),
                             n_inputs = NULL, lat_deg = 35,
                             ponding = FALSE, sowing_dates = NULL) {
  weather <- weather_complete(weather, lat_deg, t_base = crop$tbase)
  irrig <- if ("irrig" %in% names(weather))
    ifelse(is.na(weather$irrig), 0, weather$irrig) else rep(0, nrow(weather))
  if (!is.null(n_inputs)) n_inputs$date <- as.Date(n_inputs$date)
  if (!is.null(sowing_dates)) sowing_dates <- as.Date(sowing_dates)
  ## methane / residue defaults (match ch4_lite_step defaults)
  ch4_def <- list(ch4_vr_max = 0.005, ch4_vs_max = 5e-6, ch4_kr = 10,
                  ch4_ks = 10, ch4_ko2 = 5, ch4_eta_inhib = 0.1,
                  ch4_f_ch4_co2 = 0.3, ch4_k_diff = 0.05,
                  ch4_o2_rol_rate = 0.3, residue_return_frac = 0.3)
  for (nm in names(ch4_def))
    if (is.null(params[[nm]])) params[[nm]] <- ch4_def[[nm]]

  ## ponding options
  pond_on <- !isFALSE(ponding)
  pond_opt <- list(bund_mm = 80, k_perc = 2, k_evap = 1.0,
                   k_oxw = 0.5, k_transfer = 0.3, target_mm = NULL,
                   target_schedule = NULL)
  if (is.list(ponding))
    pond_opt[names(ponding)] <- ponding
  ## target_schedule: data.frame(date, target_mm); step function,
  ## value holds until next row (shallow -> deep -> drainage -> refill)
  if (!is.null(pond_opt$target_schedule)) {
    ts <- pond_opt$target_schedule
    ts$date <- as.Date(ts$date); ts <- ts[order(ts$date), ]
    pond_opt$target_schedule <- ts
  }
  pond_mm <- 0; ch4_diss <- 0; n2o_diss <- 0

  n_layer <- nrow(soil)
  depth_m <- soil$depth_mm / 1000
  zmid <- cumsum(soil$depth_mm) - soil$depth_mm / 2

  theta <- soil$theta_init
  c_litter <- soil$c_litter; c_humus <- soil$c_humus
  nh4 <- soil$nh4; no3 <- soil$no3
  ch4_con <- if ("ch4_con" %in% names(soil)) soil$ch4_con else rep(0, n_layer)

  pstate <- plant_init(crop)
  n_day <- nrow(weather)

  ## soil oxygen module state: previous day's heterotrophic
  ## respiration per layer drives today's O2 profile (steady state)
  o2_on <- isTRUE(params$use_o2_module)
  if (o2_on) {
    dp <- spacsys_default_params()
    for (nm in grep("^o2_|^n2o_ratio_", names(dp), value = TRUE))
      if (is.null(params[[nm]])) params[[nm]] <- dp[[nm]]
  }
  co2_het_prev <- rep(0.5, n_layer)
  o2_prof <- NULL
  o2_top_v <- o2_root_v <- numeric(n_day)
  out <- data.frame(
    date = weather$date, dindex = 0, lai = 0,
    w_leaf = 0, w_stem = 0, w_root = 0, w_grain = 0, growth = 0,
    n_uptake = 0, f_t = 1, f_w = 1, f_n = 1,
    pet = 0, aet = 0, swc_root = 0, drainage = 0, runoff = 0,
    n2o = 0, no = 0, n_leached = 0, n_runoff = 0, n_mineralised = 0,
    n_nitrified = 0, n_denitrified = 0, co2_c = 0,
    ch4 = 0, co2_auto_c = 0, co2_total_c = 0, pond_mm = 0
  )

  for (d in seq_len(n_day)) {
    tavg <- weather$tavg[d]

    ## annual sowing: reset crop, keep soil pools; residue to litter
    if (!is.null(sowing_dates) && weather$date[d] %in% sowing_dates) {
      standing_c <- 0.45 * (pstate$w_leaf + pstate$w_stem +
                            pstate$w_root + pstate$w_grain)
      c_litter[1] <- c_litter[1] +
        params$residue_return_frac * standing_c
      pstate <- plant_init(crop)
    }

    ## fertiliser events -> top layer
    if (!is.null(n_inputs)) {
      ev <- n_inputs[n_inputs$date == weather$date[d], , drop = FALSE]
      if (nrow(ev) > 0) {
        if ("nh4_add" %in% names(ev)) nh4[1] <- nh4[1] + sum(ev$nh4_add)
        if ("no3_add" %in% names(ev)) no3[1] <- no3[1] + sum(ev$no3_add)
      }
    }

    ## surface water: ponding module or direct infiltration
    pet <- weather$pet[d]
    overflow_mm <- 0
    if (pond_on) {
      tgt <- pond_opt$target_mm
      if (!is.null(pond_opt$target_schedule)) {
        ts <- pond_opt$target_schedule
        k <- findInterval(weather$date[d], ts$date)
        if (k >= 1) tgt <- ts$target_mm[k]
      }
      pw <- pond_water_step(pond_mm, weather$precip[d], irrig[d], pet,
                            theta[1], soil$sat[1], soil$depth_mm[1],
                            bund_mm = pond_opt$bund_mm,
                            k_perc = pond_opt$k_perc,
                            k_evap = pond_opt$k_evap,
                            target_mm = tgt)
      pond_mm <- pw$pond_mm
      theta[1] <- pw$theta_top
      overflow_mm <- pw$overflow_mm
      pet_in <- max(0, pet - pw$evap_mm)
      ## plow pan: saturated topsoil does not drain while ponded
      fc_eff <- soil$fc
      if (pond_mm > 1) fc_eff[1] <- soil$sat[1]
      w <- soil_water_step(theta, 0, pet_in, fc_eff,
                           soil$wp, soil$sat, soil$depth_mm)
      w$drainage_mm <- w$drainage_mm + pw$perc_mm
    } else {
      precip_in <- weather$precip[d] + irrig[d]
      pet_in <- pet
      ## PET split into potential transpiration / soil evaporation
      w <- soil_water_step(theta, precip_in, pet_in,
                           soil$fc, soil$wp, soil$sat, soil$depth_mm,
                           infil_cap_mm = params$infil_cap_mm)
    }
    pt <- pet_in * (1 - exp(-crop$kext * pstate$lai))
    theta <- w$theta
    at <- if (pet_in > 0) w$aet_mm * pt / pet_in else 0
    f_w <- if (pt > 0.01) min(1, at / pt) else 1

    ## nitrate leaching with deep drainage (bottom layer)
    water_mm <- theta * soil$depth_mm
    leach_frac <- min(w$drainage_mm / max(sum(water_mm), 1e-6), 1)
    leached <- no3[n_layer] * leach_frac
    no3[n_layer] <- no3[n_layer] - leached

    ## mineral N loss with surface runoff (top layer; in paddy mode this
    ## includes bund-overflow water exchanging with the surface soil).
    ## Proportional to runoff / top-layer mobile water, scaled by
    ## params$runoff_n_coef (0 = no loss, 1 = fully mixed).
    runoff_tot <- w$runoff_mm + overflow_mm
    n_runoff <- 0
    if (runoff_tot > 1e-9) {
      top_water <- max(theta[1] * soil$depth_mm[1], 1e-6)
      f_ex <- params$runoff_n_coef * min(runoff_tot / top_water, 1)
      n_top <- nh4[1] + no3[1]
      n_runoff <- min(n_top * f_ex, n_top)
      if (n_top > 0) {
        nh4[1] <- nh4[1] - n_runoff * nh4[1] / n_top
        no3[1] <- no3[1] - n_runoff * no3[1] / n_top
      }
    }

    ## plant N availability: max daily uptake fraction of the mineral N
    ## pool in rooted layers (single weighting -- see note below)
    rw <- root_weights(zmid, pstate$root_depth_mm)
    rooted <- zmid <= pstate$root_depth_mm
    n_avail <- params$up_frac_max * sum((nh4 + no3) * rooted)

    ## crop growth (updates phenology, biomass, N uptake, litter)
    g <- plant_growth_step(pstate, weather$rad[d], tavg, weather$gdd[d],
                           f_w, n_avail, crop)
    pstate <- g$state

    ## distribute N uptake over rooted layers (NH4 first, then NO3),
    ## capped by the local pool; report what was actually removed
    up_tot <- g$n_uptake
    up_actual <- 0
    for (i in seq_len(n_layer)) {
      up_i <- up_tot * rw[i]
      up_nh4 <- min(nh4[i], up_i * nh4[i] / max(nh4[i] + no3[i], 1e-9))
      up_no3 <- min(no3[i], up_i - up_nh4)
      nh4[i] <- nh4[i] - up_nh4
      no3[i] <- no3[i] - up_no3
      up_actual <- up_actual + up_nh4 + up_no3
    }
    ## correct bookkeeping where local pools were depleted
    pstate$n_uptake <- pstate$n_uptake - (up_tot - up_actual)

    ## soil oxygen profile from today's moisture + yesterday's
    ## respiration (module on: O2 replaces WFPS proxies in soil C/N)
    if (o2_on) {
      o2_prof <- soil_o2_profile(theta, soil$sat, soil$depth_mm,
                                 co2_het_prev, t_soil = tavg,
                                 rq = params$o2_rq)
      o2_top_v[d] <- o2_prof[1]
      o2_root_v[d] <- sum(o2_prof * rw)
    }

    ## soil C/N per layer
    theta_pct <- theta * 100
    co2_het <- numeric(n_layer)
    n2o_soil <- 0
    for (i in seq_len(n_layer)) {
      s <- soilcn_lite_step(
        list(c_litter = c_litter[i], c_humus = c_humus[i],
             nh4 = nh4[i], no3 = no3[i]),
        tsoil = tavg, theta_pct = theta_pct[i],
        sat_pct = soil$sat[i] * 100, ph = soil$ph[i],
        depth_m = depth_m[i],
        o2_pct = if (o2_on) o2_prof[i] else NULL,
        params = params)
      c_litter[i] <- s$pools$c_litter; c_humus[i] <- s$pools$c_humus
      nh4[i] <- s$pools$nh4; no3[i] <- s$pools$no3
      n2o_soil <- n2o_soil + s$n2o
      out$no[d] <- out$no[d] + s$no
      out$n_mineralised[d] <- out$n_mineralised[d] + s$n_mineralised
      out$n_nitrified[d] <- out$n_nitrified[d] + s$n_nitrified
      out$n_denitrified[d] <- out$n_denitrified[d] + s$n_denitrified
      out$co2_c[d] <- out$co2_c[d] + s$co2_c
      co2_het[i] <- s$co2_c
    }
    co2_het_prev <- co2_het

    ## methane per layer (manual eq. 210-215, lite pool formulation).
    ## Substrate = anoxic (root + heterotrophic) respiration.
    ## Plant-transported + ebullition CH4 bypass ponded water;
    ## diffusive CH4 dissolves when ponded.
    ch4_diff <- 0; ch4_bypass <- 0
    for (i in seq_len(n_layer)) {
      wfps_i <- min(1, theta[i] / soil$sat[i])
      anox_i <- f_water_denitrif(wfps_i * 100, 100, 60, 1)
      r_root_co2 <- 0.015 * (pstate$w_root * rw[i]) * 2^((tavg - 20) / 10)
      r_sub <- (r_root_co2 + params$f_het_meth * co2_het[i] * 44 / 12) * anox_i
      m <- ch4_lite_step(ch4_con = ch4_con[i], t_soil = tavg,
                         wfps = wfps_i, theta = theta[i],
                         depth_m = depth_m[i], r_substrate = r_sub,
                         w_root = pstate$w_root * rw[i],
                         w_leaf = pstate$w_leaf, f_root = rw[i],
                         z_mid = zmid[i] / 1000,
                         bulk_density = soil$bulk_density[i],
                         vr_max = params$ch4_vr_max,
                         vs_max = params$ch4_vs_max,
                         kr_ch4 = params$ch4_kr,
                         ks_ch4 = params$ch4_ks,
                         ko2 = params$ch4_ko2,
                         eta_inhib = params$ch4_eta_inhib,
                         f_ch4_co2 = params$ch4_f_ch4_co2,
                         k_diff = params$ch4_k_diff,
                         o2_rol_rate = params$ch4_o2_rol_rate)
      ch4_con[i] <- m$ch4_con
      ch4_diff <- ch4_diff + m$diffusion
      ch4_bypass <- ch4_bypass + m$plant_transport + m$ebullition
    }

    ## dissolved-gas routing through ponded water (optional module)
    if (pond_on) {
      pg <- pond_gas_step(ch4_in = ch4_diff, n2o_in = n2o_soil,
                          ebu_in = ch4_bypass,
                          ch4_diss = ch4_diss, n2o_diss = n2o_diss,
                          pond_m = pond_mm / 1000, t_water = tavg,
                          k_oxw = pond_opt$k_oxw,
                          k_transfer = pond_opt$k_transfer)
      ch4_diss <- pg$ch4_diss; n2o_diss <- pg$n2o_diss
      out$ch4[d] <- pg$ch4_flux
      out$n2o[d] <- pg$n2o_flux
    } else {
      out$ch4[d] <- ch4_diff + ch4_bypass
      out$n2o[d] <- n2o_soil
    }

    ## autotrophic CO2: root + shoot maintenance + growth respiration.
    ## The anoxic fraction of root respiration is diverted to CH4
    ## (see ch4_lite_step) and excluded here.
    wfps_root <- sum(pmin(1, theta / soil$sat) * rw)
    anox <- f_water_denitrif(wfps_root * 100, 100, 60, 1)
    ca <- co2_autotrophic(w_root = pstate$w_root,
                          w_shoot = pstate$w_leaf + pstate$w_stem +
                            pstate$w_grain,
                          growth = g$growth, t_soil = tavg, t_air = tavg,
                          anoxic_frac = anox)
    out$co2_auto_c[d] <- ca$co2_auto
    out$co2_total_c[d] <- out$co2_c[d] + ca$co2_auto

    ## litter return to top layer
    c_litter[1] <- c_litter[1] + g$litter_c

    ## record
    out$dindex[d] <- g$dindex; out$lai[d] <- pstate$lai
    out$w_leaf[d] <- pstate$w_leaf; out$w_stem[d] <- pstate$w_stem
    out$w_root[d] <- pstate$w_root; out$w_grain[d] <- pstate$w_grain
    out$growth[d] <- g$growth; out$n_uptake[d] <- up_actual
    out$f_t[d] <- g$f_t; out$f_w[d] <- f_w; out$f_n[d] <- g$f_n
    out$pet[d] <- pet; out$aet[d] <- w$aet_mm
    out$swc_root[d] <- sum(theta * rw)
    out$drainage[d] <- w$drainage_mm
    out$runoff[d] <- w$runoff_mm + overflow_mm
    out$n_leached[d] <- leached
    out$n_runoff[d] <- n_runoff
    out$pond_mm[d] <- pond_mm
  }
  ## O2 columns exist only when the module ran (output schema stays
  ## identical to < 0.8.0 otherwise)
  if (o2_on) {
    out$o2_top <- o2_top_v
    out$o2_root <- o2_root_v
  }
  out
}
