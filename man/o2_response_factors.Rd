\name{o2_response_factors}
\alias{o2_response_factors}
\title{Oxygen response factors for nitrification / denitrification}
\description{
Translates a soil O2 concentration (\%) into the three factors by
which O2 controls N2O production: \code{f_denit} (denitrification
activity, a decreasing Hill function of O2; half-activity at
\code{o2_k_denit}), \code{f_nit_o2} (nitrification O2 limitation,
Michaelis-Menten in O2, normalised to 1 in free air so well-aerated
behaviour is unchanged) and \code{n2o_ratio} (the N2O/(N2O+N2)
product ratio of denitrification, increasing with O2 between
\code{n2o_ratio_min} under anoxia and \code{n2o_ratio_max},
consistent with the global denitrification synthesis in which the
ratio rises with soil O2 content; observed mean ~0.33).
}
\usage{o2_response_factors(o2_pct, params = spacsys_default_params())}
\arguments{
\item{o2_pct}{soil O2 concentration (\% by volume), scalar or vector.}
\item{params}{parameter list from \code{\link{spacsys_default_params}}
(uses \code{o2_k_denit}, \code{o2_exp_denit}, \code{o2_km_nit},
\code{o2_k_ratio}, \code{n2o_ratio_min}, \code{n2o_ratio_max}).}
}
\value{A list with \code{f_denit}, \code{f_nit_o2} and \code{n2o_ratio},
each the length of \code{o2_pct}.}
\references{
Butterbach-Bahl, K. et al. (2013). Nitrous oxide emissions from
soils: how well do we understand the processes and their controls?
Philosophical Transactions of the Royal Society B 368, 20130122.

Bateman, E.J. & Baggs, E.M. (2005). Contributions of nitrification
and denitrification to N2O emissions from soils at different
water-filled pore space. Biology and Fertility of Soils 41, 379-388.
}
\examples{o2_response_factors(c(20.9, 10, 2, 0.2))}
