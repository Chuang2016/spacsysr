## Soil oxygen module ------------------------------------------------------------
## Steady-state O2 diffusion-consumption profile (Millington & Quirk
## gas diffusivity) coupled to O2 control of nitrification,
## denitrification and the N2O/(N2O+N2) product ratio. Motivation:
## soil O2 is the proximal driver that WFPS only proxies -- it is set
## by the balance between diffusive supply (falls steeply as pores
## fill with water) and respiratory consumption (rises with
## temperature), which is why N2O "hot moments" follow fertilisation
## plus rain (Linn & Doran 1984; Butterbach-Bahl et al. 2013).
## References: Millington & Quirk (1961) Trans. Faraday Soc. 57;
## Bateman & Baggs (2005) Biol. Fertil. Soils 41; global denitrification
## synthesis (Agric. Ecosyst. Environ. 2022): denitrification rate
## decreases and the N2O product ratio increases with soil O2 content.

#' Soil gas diffusivity (Millington-Quirk)
#'
#' Relative gas diffusivity \eqn{D_p/D_0} of a soil from its
#' air-filled porosity and total porosity:
#' \eqn{D_p/D_0 = \epsilon^{10/3} / \Phi^2}, the widely used
#' Millington & Quirk (1961) model (best-performing of the classical
#' models for intact soils; Jin & Jury 1996).
#'
#' @param eps_air air-filled porosity (m3 air m-3 soil), scalar or
#'   vector.
#' @param porosity total porosity (m3 pore m-3 soil), same length or
#'   scalar.
#' @return Relative diffusivity \eqn{D_p/D_0} in [0, 1].
#' @examples
#' gas_diffusivity_mq(0.25, 0.50)   # moist loam
#' gas_diffusivity_mq(0.05, 0.50)   # near-saturated: ~100x lower
#' @export
gas_diffusivity_mq <- function(eps_air, porosity) {
  eps_air <- pmax(eps_air, 0)
  eps_air^(10 / 3) / porosity^2
}

#' Steady-state soil oxygen profile
#'
#' Solves the 1-D steady-state diffusion-consumption balance for soil
#' O2: atmospheric O2 (20.9\%) diffuses downward through each layer
#' (Millington-Quirk diffusivity from the layer's air-filled porosity)
#' while heterotrophic respiration consumes it. At steady state the
#' downward O2 flux across any depth equals the total consumption
#' below it (no-flux bottom boundary), so the concentration at each
#' layer midpoint follows by integrating the flux/diffusivity ratio
#' from the surface. Respiration is taken from the previous day in
#' the coupled driver (see \code{\link{spacsys_lite_run}}); for
#' standalone use pass any per-layer respiration estimate.
#'
#' @param theta volumetric water content per layer (m3 m-3).
#' @param sat saturated water content (= porosity) per layer.
#' @param depth_mm layer thickness per layer (mm).
#' @param resp_c heterotrophic respiration per layer (g C m-2 d-1);
#'   converted to O2 demand with the respiratory quotient
#'   (\code{rq} mol O2 per mol CO2; g O2 = g C x 32/12 x rq).
#' @param t_soil soil temperature (deg C), scalar; corrects the
#'   free-air diffusivity (\eqn{D_0 \propto T^{1.75}}).
#' @param o2_atm atmospheric O2 concentration (\%).
#' @param rq respiratory quotient (default 1).
#' @return O2 concentration (\% by volume) at each layer midpoint,
#'   floored at 0.
#' @examples
#' ## dry vs wet loam, same respiration: wet profile turns anoxic
#' soil_o2_profile(theta = c(0.20, 0.22, 0.24), sat = c(0.45, 0.45, 0.45),
#'                 depth_mm = c(200, 300, 500), resp_c = c(3, 1.5, 0.5))
#' soil_o2_profile(theta = c(0.40, 0.42, 0.44), sat = c(0.45, 0.45, 0.45),
#'                 depth_mm = c(200, 300, 500), resp_c = c(3, 1.5, 0.5))
#' @export
soil_o2_profile <- function(theta, sat, depth_mm, resp_c,
                            t_soil = 20, o2_atm = 20.9, rq = 1.0) {
  n <- length(theta)
  if (length(resp_c) == 1) resp_c <- rep(resp_c, n)
  dz <- depth_mm / 1000                              # m
  eps_air <- pmax(sat - theta, 0.001)
  d0 <- 1.73 * ((t_soil + 273.15) / 293.15)^1.75     # m2 d-1, O2 in air
  diff <- gas_diffusivity_mq(eps_air, sat) * d0      # m2 d-1 per layer
  r_o2 <- pmax(resp_c, 0) * (32 / 12) * rq           # g O2 m-2 d-1
  flux_top <- rev(cumsum(rev(r_o2)))                 # flux at layer tops
  c_atm <- o2_atm / 100 * 1331                       # g O2 m-3 in air
  o2_g <- numeric(n)
  cum_drop <- 0
  for (i in seq_len(n)) {
    o2_g[i] <- c_atm - cum_drop -
      flux_top[i] * (dz[i] / 2) / diff[i]
    cum_drop <- cum_drop + flux_top[i] * dz[i] / diff[i]
  }
  pmax(o2_g / 1331 * 100, 0)
}

#' Oxygen response factors for nitrification / denitrification
#'
#' Translates a soil O2 concentration (\%) into the three factors by
#' which O2 controls N2O production:
#' \itemize{
#'   \item \code{f_denit}: denitrification activity, a decreasing
#'     Hill function of O2 (denitrification is inhibited by O2;
#'     half-activity at \code{o2_k_denit}).
#'   \item \code{f_nit_o2}: nitrification O2 limitation,
#'     Michaelis-Menten in O2, normalised to 1 in free air so that
#'     well-aerated behaviour is unchanged.
#'   \item \code{n2o_ratio}: the N2O/(N2O+N2) product ratio of
#'     denitrification, increasing with O2 between
#'     \code{n2o_ratio_min} (near-complete reduction to N2 under
#'     anoxia) and \code{n2o_ratio_max}, consistent with the global
#'     denitrification synthesis (ratio rises with soil O2 content;
#'     observed mean ~0.33).
#' }
#'
#' @param o2_pct soil O2 concentration (\% by volume), scalar or
#'   vector.
#' @param params parameter list from
#'   \code{\link{spacsys_default_params}} (uses \code{o2_k_denit},
#'   \code{o2_exp_denit}, \code{o2_km_nit}, \code{o2_k_ratio},
#'   \code{n2o_ratio_min}, \code{n2o_ratio_max}).
#' @return A list with \code{f_denit}, \code{f_nit_o2} and
#'   \code{n2o_ratio}, each the length of \code{o2_pct}.
#' @examples
#' o2_response_factors(c(20.9, 10, 2, 0.2))
#' @export
o2_response_factors <- function(o2_pct,
                                params = spacsys_default_params()) {
  f_denit <- 1 / (1 + (o2_pct / params$o2_k_denit)^params$o2_exp_denit)
  f_nit <- (o2_pct / (o2_pct + params$o2_km_nit)) /
    (20.9 / (20.9 + params$o2_km_nit))
  ratio <- params$n2o_ratio_min +
    (params$n2o_ratio_max - params$n2o_ratio_min) *
    o2_pct / (o2_pct + params$o2_k_ratio)
  list(f_denit = f_denit, f_nit_o2 = f_nit, n2o_ratio = ratio)
}
