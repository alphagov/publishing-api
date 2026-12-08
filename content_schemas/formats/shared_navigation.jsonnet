(import "shared/default_format.jsonnet") + {
  document_type: "shared_navigation",
  base_path: "optional",
  routes: "optional",
  rendering_app: "optional",
  definitions: {
    details: {
      type: "object",
      additionalProperties: false,
      required: [
        "ordered_navigation_items",
      ],
      properties: {
        ordered_navigation_items: {
          description: "The child pages in the navigation menu, in menu order. Each content_id is also one of the `navigation_items` links. The page that owns the navigation is not listed here; it is the first `navigation_items` link.",
          type: "array",
          items: {
            type: "object",
            additionalProperties: false,
            required: [
              "content_id",
            ],
            properties: {
              content_id: {
                "$ref": "#/definitions/guid",
              },
            },
          },
        },
      },
    },
  },
  // Deliberately only an edition link: the navigation is edited, drafted and published
  // alongside the pages it contains, so it must not be a link set link.
  edition_links: (import "shared/base_edition_links.jsonnet") + {
    navigation_items: "The pages that make up this navigation menu, starting with the page that owns it (such as a mini site landing page).",
  },
}
