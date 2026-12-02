//! A visible panel rectangle inside a controller's larger scanout mode.

use std::sync::OnceLock;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(super) struct Viewport {
    pub x: u32,
    pub y: u32,
    pub width: u32,
    pub height: u32,
}

#[derive(Debug)]
struct Configuration {
    output: String,
    viewport: Viewport,
}

impl Configuration {
    fn parse(value: &str) -> Result<Self, String> {
        let fields: Vec<_> = value.split(',').collect();
        if fields.len() != 5 || fields[0].trim().is_empty() {
            return Err("DENIAL_OUTPUT_VIEWPORT needs OUTPUT,X,Y,WIDTH,HEIGHT".into());
        }
        let number = |index: usize| {
            fields[index]
                .trim()
                .parse::<u32>()
                .map_err(|_| "invalid panel viewport coordinate".to_owned())
        };
        let viewport = Viewport {
            x: number(1)?,
            y: number(2)?,
            width: number(3)?,
            height: number(4)?,
        };
        if viewport.width == 0 || viewport.height == 0 {
            return Err("panel viewport must have a positive size".into());
        }
        Ok(Self {
            output: fields[0].trim().to_owned(),
            viewport,
        })
    }

    fn for_mode(&self, output: &str, width: u32, height: u32) -> Result<Viewport, String> {
        if output != self.output {
            return Ok(Viewport {
                x: 0,
                y: 0,
                width,
                height,
            });
        }
        let view = self.viewport;
        if view
            .x
            .checked_add(view.width)
            .is_none_or(|edge| edge > width)
            || view
                .y
                .checked_add(view.height)
                .is_none_or(|edge| edge > height)
        {
            return Err(format!(
                "visible panel rectangle exceeds {output}'s {width}x{height} mode"
            ));
        }
        Ok(view)
    }
}

pub(super) fn for_mode(output: &str, width: u32, height: u32) -> Result<Viewport, String> {
    static CONFIGURATION: OnceLock<Result<Option<Configuration>, String>> = OnceLock::new();
    let config = CONFIGURATION.get_or_init(|| {
        std::env::var("DENIAL_OUTPUT_VIEWPORT")
            .ok()
            .map(|value| Configuration::parse(&value))
            .transpose()
    });
    match config {
        Ok(Some(config)) => config.for_mode(output, width, height),
        Ok(None) => Ok(Viewport {
            x: 0,
            y: 0,
            width,
            height,
        }),
        Err(error) => Err(error.clone()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn panel_inside_the_scanout_has_its_own_size_and_origin() {
        let config = Configuration::parse("DSI-1,107,0,266,960").unwrap();
        assert_eq!(
            config.for_mode("DSI-1", 480, 960).unwrap(),
            Viewport {
                x: 107,
                y: 0,
                width: 266,
                height: 960
            }
        );
        assert_eq!(
            config.for_mode("HDMI-A-1", 1920, 1080).unwrap(),
            Viewport {
                x: 0,
                y: 0,
                width: 1920,
                height: 1080
            }
        );
    }

    #[test]
    fn an_invalid_rectangle_cannot_change_scanout() {
        for value in ["DSI-1,0,0,0,100", "DSI-1,-1,0,10,10", "DSI-1,1,2,3"] {
            assert!(Configuration::parse(value).is_err());
        }
        for value in ["DSI-1,400,0,266,960", "DSI-1,4294967295,0,266,960"] {
            assert!(
                Configuration::parse(value)
                    .unwrap()
                    .for_mode("DSI-1", 480, 960)
                    .is_err()
            );
        }
    }
}
