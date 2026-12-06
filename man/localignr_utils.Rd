\name{localignr_utils}
\alias{localignr_find_tool}
\alias{localignr_log_dir}
\alias{localignr_log_file}
\title{LocAlignR Executable Discovery and Log Paths}
\description{
Utilities for locating external alignment executables and retrieving
the paths used for LocAlignR application startup logs.
}
\usage{
localignr_find_tool(tool, env_var = NULL)

localignr_log_dir()

localignr_log_file()
}
\arguments{
  \item{tool}{
    Character string specifying the name of an external executable,
    such as \code{"blastp"} or \code{"diamond"}.
  }
  \item{env_var}{
    Optional character string specifying the name of an environment
    variable containing the path to the executable. Used as a
    fallback when the executable cannot be found on the system PATH.
  }
}
\details{
  \code{localignr_find_tool()} searches the system PATH first.
  If the executable cannot be found, it checks the specified
  environment variable, when provided. On Windows, the executable
  name is automatically given an \code{.exe} suffix if necessary.

  \code{localignr_log_dir()} returns the logs subdirectory within
  the platform-specific LocAlignR user cache directory.

  \code{localignr_log_file()} returns the path to the application
  startup log within that directory.

  The log path functions do not create directories or files.
}
\value{
  \code{localignr_find_tool()} returns a character string containing
  the normalized executable path, or an empty string if the
  executable cannot be located.

  \code{localignr_log_dir()} returns a character string containing
  the application log directory path.

  \code{localignr_log_file()} returns a character string containing
  the application startup log file path.
}
\examples{
localignr_find_tool("blastp")
localignr_find_tool("diamond", "DIAMOND_BIN")

localignr_log_dir()
localignr_log_file()
}
\seealso{
  \code{\link[base]{Sys.which}},
  \code{\link[tools]{R_user_dir}}
}
\keyword{utilities}
