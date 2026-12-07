class LinkExpansion::LinkReference
  def valid_link_node?(node)
    return true if node.link_types_path.length == 1

    rules.link_expansion.valid_link_types_path?(node.link_types_path)
  end

  def root_links_by_link_type(content_id:, locale:, with_drafts: false)
    direct = own_links(content_id)
    reverse = linked_to(content_id, rules.reverse_links)
    edition = edition_links(content_id, locale, with_drafts)

    reverse.merge(direct).merge(edition)
  end

  def child_links_by_link_type(
    content_id:,
    link_types_path:,
    locale:,
    with_drafts: false,
    parent_content_ids: [],
    might_have_own_links: true,
    might_be_linked_to: true
  )
    links = {}

    if might_have_own_links
      own_links = child_own_links(content_id, link_types_path, parent_content_ids)
      links.merge!(own_links)
    end

    if might_be_linked_to
      linked_to = child_linked_to(content_id, link_types_path, parent_content_ids)
      links.merge!(linked_to)
    end

    edition = child_edition_links(content_id, locale, with_drafts, link_types_path, parent_content_ids)

    # Edition links take precedence over link set links of the same link type
    links.merge(edition)
  end

private

  def child_edition_links(content_id, locale, with_drafts, link_types_path, parent_content_ids)
    direct_link_types = rules.link_expansion.allowed_direct_link_types(link_types_path)
    reverse_link_types = rules.link_expansion.allowed_reverse_link_types(link_types_path)

    from_links = Queries::EditionLinks.from(
      content_id,
      locale:,
      with_drafts:,
      allowed_link_types: direct_link_types,
      parent_content_ids:,
    )

    to_links = Queries::EditionLinks.to(
      content_id,
      locale:,
      with_drafts:,
      allowed_link_types: rules.reverse_to_direct_link_types(reverse_link_types),
      parent_content_ids:,
    )

    rules.reverse_link_types_hash(to_links).merge(from_links)
  end

  def child_own_links(content_id, link_types_path = [], parent_content_ids = [])
    allowed_link_types = rules.link_expansion
      .allowed_direct_link_types(link_types_path)

    return {} if allowed_link_types.empty?

    own_links(content_id, allowed_link_types, link_types_path, parent_content_ids)
  end

  def own_links(content_id, allowed_link_types = nil, link_types_path = [], parent_content_ids = [])
    next_allowed_link_types_from = rules.link_expansion
      .next_allowed_direct_link_types(allowed_link_types, link_types_path, reverse_to_direct: true)
    next_allowed_link_types_to = rules.link_expansion
      .next_allowed_reverse_link_types(allowed_link_types, link_types_path, reverse_to_direct: true)

    Queries::Links.from(
      content_id,
      allowed_link_types:,
      parent_content_ids:,
      next_allowed_link_types_from:,
      next_allowed_link_types_to:,
    )
  end

  def child_linked_to(content_id, link_types_path = [], parent_content_ids = [])
    allowed_link_types = rules.link_expansion
      .allowed_reverse_link_types(link_types_path)

    return {} if allowed_link_types.empty?

    linked_to(content_id, allowed_link_types, link_types_path, parent_content_ids)
  end

  def linked_to(content_id, allowed_link_types = nil, link_types_path = [], parent_content_ids = [])
    next_allowed_link_types_from = rules.link_expansion
      .next_allowed_direct_link_types(allowed_link_types, link_types_path, reverse_to_direct: true)
    next_allowed_link_types_to = rules.link_expansion
      .next_allowed_reverse_link_types(allowed_link_types, link_types_path, reverse_to_direct: true)

    links = Queries::Links.to(
      content_id,
      allowed_link_types: rules.reverse_to_direct_link_types(allowed_link_types),
      parent_content_ids:,
      next_allowed_link_types_from:,
      next_allowed_link_types_to:,
    )

    rules.reverse_link_types_hash(links)
  end

  def edition_links(content_id, locale, with_drafts)
    from_links = Queries::EditionLinks.from(
      content_id,
      locale:,
      with_drafts:,
      allowed_link_types: nil,
    )

    to_links = Queries::EditionLinks.to(
      content_id,
      locale:,
      with_drafts:,
      allowed_link_types: rules.reverse_to_direct_link_types(rules.reverse_links),
    )

    to_links = rules.reverse_link_types_hash(to_links)
    to_links.merge(from_links)
  end

  def rules
    ExpansionRules
  end
end
