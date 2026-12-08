# SPDX-License-Identifier: AGPL-3.0-only
if Application.compile_env(:bonfire_api_graphql, :modularity) != :disabled do
  if Bonfire.Common.Extend.module_enabled?(Bonfire.ValueFlows.API.Schema) do
    # with ValueFlows
    defmodule Bonfire.API.GraphQL.Schema do
      @moduledoc """
      Root GraphQL Schema, with ValueFlows included. 
      Only active if the `Bonfire.API.GraphQL` extension is present.
      """

      use Absinthe.Schema
      use Absinthe.Relay.Schema, :modern
      @schema_provider Absinthe.Schema.PersistentTerm

      # @pipeline_modifier Bonfire.API.GraphQL.SchemaPipelines

      import Untangle

      alias Bonfire.API.GraphQL.SchemaUtils
      alias Bonfire.API.GraphQL.Middleware.CollapseErrors
      alias Absinthe.Resolution.Helpers

      @doc """
      Define dataloaders
      see https://hexdocs.pm/absinthe/1.4.6/ecto.html#dataloader
      """
      def context(ctx) do
        loader =
          Dataloader.new()
          |> Dataloader.add_source(
            Needle.Pointer,
            Bonfire.Common.Needles.dataloader(ctx)
          )
          |> Dataloader.add_source(
            :user_interactions,
            Bonfire.Social.API.UserInteractionsDataloader.data()
          )
          |> Dataloader.add_source(
            :follow_counts,
            Bonfire.Me.API.FollowCountsDataloader.data()
          )
          |> Dataloader.add_source(
            :visibility,
            Bonfire.Boundaries.API.VisibilityDataloader.data()
          )
          |> Dataloader.add_source(
            :poll_vote_state,
            Bonfire.Poll.API.VoteStateDataloader.data()
          )
          |> Dataloader.add_source(
            :status_counts,
            Bonfire.Posts.API.StatusCountsDataloader.data()
          )
          |> Dataloader.add_source(
            :settings,
            Bonfire.Me.API.SettingsDataloader.data()
          )
          |> Dataloader.add_source(
            :characters,
            Bonfire.Me.API.CharactersDataloader.data()
          )

        Map.put(ctx, :loader, loader)
      end

      def plugins do
        [
          Absinthe.Middleware.Async,
          Absinthe.Middleware.Batch,
          Absinthe.Middleware.Dataloader
        ] ++
          Absinthe.Plugin.defaults()
      end

      def middleware(middleware, field, object) do
        # [{Bonfire.API.GraphQL.Middleware.Debug, :start}] ++
        # root fields need a login unless marked `meta public: true`
        Bonfire.API.GraphQL.Middleware.EnsureAuthorizedAPIClient.middleware(
          middleware,
          field,
          object
        ) ++ [CollapseErrors]
      end

      import_types(Absinthe.Type.Custom)

      import_types(Bonfire.API.GraphQL.JSON)
      import_types(Bonfire.API.GraphQL.Cursor)

      import_types(Bonfire.API.GraphQL.CommonSchema)

      # ValueFlows' connections follow vf-graphql's `PageInfo`, which has `totalCount` and `pageLimit` besides the fields of Relay's `PageInfo`. Relay connections elsewhere leave them null.
      extend object :page_info do
        field(:total_count, :integer)
        field(:page_limit, :integer)
      end

      # Extension Modules
      import_types(Bonfire.Me.API.GraphQL)
      import_types(Bonfire.Social.API.GraphQL)
      # import_types(Bonfire.Social.Events.API.GraphQL)
      # TODO: how to modularise: an extension's types only when it is there (bonfire_gatherings may not be in a flavour's deps, and the schema then fails to compile)
      # import_types(Bonfire.Gatherings.API.APActivityEventsGraphQL)
      import_types(Bonfire.Social.Graph.API.GraphQL)
      import_types(Bonfire.Notify.API.GraphQL)
      import_types(Bonfire.Federate.ActivityPub.API.GraphQL)
      import_types(Bonfire.Files.API.GraphQL)

      import_types(Bonfire.Poll.API.GraphQL)
      import_types(Bonfire.Messages.API.GraphQL)

      # import_types(CommonsPub.Locales.GraphQL.Schema)

      import_types(Bonfire.Boundaries.API.GraphQL)

      import_types(Bonfire.Tag.GraphQL.TagSchema)
      import_types(Bonfire.Classify.GraphQL.ClassifySchema)

      import_types(Bonfire.Quantify.Units.GraphQL)
      import_types(Bonfire.Geolocate.GraphQL)

      import_types(Bonfire.ValueFlows.API.Schema)
      # import_types(Bonfire.ValueFlows.API.Schema.Subscriptions)

      import_types(Bonfire.ValueFlows.API.Schema.Observe)

      import_types(Bonfire.Search.API.GraphQL)

      query do
        # import_fields(:common_queries)

        # Extension Modules
        import_fields(:me_queries)
        import_fields(:social_queries)
        # TODO: how to modularise (with the events types above)
        # import_fields(:events_queries)
        import_fields(:notify_queries)
        import_fields(:federation_queries)
        import_fields(:search_queries)

        import_fields(:files_queries)

        import_fields(:poll_queries)
        import_fields(:messages_queries)

        # import_fields(:profile_queries)
        # import_fields(:character_queries)
        # import_fields(:organisations_queries)

        import_fields(:boundaries_queries)

        import_fields(:tag_queries)
        import_fields(:classify_queries)

        # import_fields(:locales_queries)

        import_fields(:measurement_query)

        import_fields(:geolocation_query)

        # ValueFlows
        import_fields(:value_flows_query)
        # import_fields(:value_flows_extra_queries)

        import_fields(:valueflows_observe_queries)
      end

      mutation do
        import_fields(:common_mutations)

        # Extension Modules
        import_fields(:me_mutations)
        import_fields(:social_mutations)
        import_fields(:notify_mutations)

        import_fields(:files_mutations)

        import_fields(:poll_mutations)

        import_fields(:boundaries_mutations)

        import_fields(:tag_mutations)
        import_fields(:classify_mutations)

        import_fields(:geolocation_mutation)
        import_fields(:measurement_mutation)

        # ValueFlows

        import_fields(:value_flows_mutation)

        import_fields(:valueflows_observe_mutations)
      end

      subscription do
        import_fields(:social_subscriptions)
      end

      @doc """
      hydrate SDL schema with resolvers
      """
      def hydrate(%Absinthe.Blueprint{}, _) do
        SchemaUtils.hydrations_merge([
          Bonfire.Geolocate.GraphQL.Hydration,
          Bonfire.Quantify.GraphQL.Hydration,
          ValueFlows.Hydration,
          ValueFlows.Observe.Hydration
        ])
      end

      # hydrations fallback
      def hydrate(_node, _ancestors) do
        []
      end

      union :any_character do
        description(
          "Any type of character (eg. Category, Thread, Geolocation, etc), actor (eg. User/Person), or agent (eg. Organisation)"
        )

        # TODO: autogenerate from extensions
        # types(SchemaUtils.context_types)

        types([
          # :community,
          # :collection,
          :user,
          # :organisation,
          # :group,
          # :topic,
          :category,
          :spatial_thing
        ])

        resolve_type(&schema_to_api_type/2)
      end

      union :any_object do
        description("Any type of known object")

        # TODO: autogenerate from extensions or pointers
        # types(SchemaUtils.context_types)

        types([
          :post,
          :poll,
          # TODO: how to modularise (with the events types above)
          # :event,
          :user,
          # :organisation,
          # :group,
          # :topic,
          :category,
          :media,
          :tag,
          # :spatial_thing
          :other
        ])

        resolve_type(&schema_to_api_type/2)
      end

      union :any_context do
        description("Any type of known object")

        # TODO: autogenerate from extensions or pointers
        # types(SchemaUtils.context_types)

        types([
          # :community,
          # :collection,
          # :comment,
          # :flag,
          :activity,
          :post,
          :poll,
          :message,
          # TODO: how to modularise (with the events types above)
          # :event,
          :user,
          # :organisation,
          :category,
          # :group,
          # :topic,
          :media,
          :tag,
          :spatial_thing,
          :intent,
          :process,
          :economic_event,
          :boost,
          :like,
          :follow,
          :other
        ])

        resolve_type(&schema_to_api_type/2)
      end

      def schema_to_api_type(object, _ \\ nil) do
        maybe_schema_to_api_type(object) ||
          schema_to_api_type_fallback(object)
      end

      def maybe_schema_to_api_type(%Bonfire.Data.Social.APActivity{} = ap_activity),
        do: ap_activity_api_type(ap_activity)

      def maybe_schema_to_api_type(%struct{}), do: maybe_schema_to_api_type(struct)

      def maybe_schema_to_api_type(struct) do
        case struct do
          ValueFlows.Planning.Intent ->
            :intent

          ValueFlows.Process ->
            :process

          ValueFlows.EconomicEvent ->
            :economic_event

          Bonfire.Data.Identity.User ->
            :user

          Bonfire.Data.Social.Post ->
            :post

          Bonfire.Data.Social.Activity ->
            :activity

          Bonfire.Data.Social.Follow ->
            :follow

          Bonfire.Data.Social.Boost ->
            :boost

          Bonfire.Data.Social.Like ->
            :like

          Bonfire.Data.SharedUser ->
            :organisation

          Bonfire.Geolocate.Geolocation ->
            :spatial_thing

          Bonfire.Classify.Category ->
            :category

          Bonfire.Poll.Question ->
            :poll

          Bonfire.Data.Social.Message ->
            :message

          Bonfire.Tag ->
            :tag

          Bonfire.Files.Media ->
            :media

          Bonfire.Data.Social.APActivity ->
            :other

          _ ->
            nil
        end
      end

      # TODO: how to modularise (with the events types above); an event is resolved by the clauses below meanwhile
      # defp ap_activity_api_type(%{json: %{"object" => %{"type" => "Event"}}}), do: :event
      # defp ap_activity_api_type(%{json: %{"type" => "Event"}}), do: :event
      defp ap_activity_api_type(_), do: :other

      def schema_to_api_type_fallback(object, type_match_fun \\ &maybe_schema_to_api_type/1) do
        # the schema, which `maybe_schema_to_api_type/1` matches on (a category pointer is otherwise `:group`, which resolves to no API type)
        case Bonfire.Common.Types.object_type_schema(object) do
          type when is_atom(type) and not is_nil(type) ->
            debug(type, "any_context: object type recognised :-)")

            type_match_fun.(type) ||
              (
                warn(object, "any_context: no API type is defined for schema type #{inspect(type)}, you need to add it to the graphql schema module")
                nil
              )

          _ ->
            warn(object, "any_context: object resolved to an unknown type")
            :other
        end
      end
    end
  else
    # without ValueFlows
    defmodule Bonfire.API.GraphQL.Schema do
      @moduledoc """
      Root GraphQL Schema.
      Only active if the `Bonfire.API.GraphQL` extension is present.
      """

      use Absinthe.Schema
      use Absinthe.Relay.Schema, :modern
      @schema_provider Absinthe.Schema.PersistentTerm

      # @pipeline_modifier Bonfire.API.GraphQL.SchemaPipelines

      import Untangle

      alias Bonfire.API.GraphQL.SchemaUtils
      alias Bonfire.API.GraphQL.Middleware.CollapseErrors
      alias Absinthe.Resolution.Helpers

      @doc """
      Define dataloaders
      see https://hexdocs.pm/absinthe/1.4.6/ecto.html#dataloader
      """
      def context(ctx) do
        loader =
          Dataloader.new()
          |> Dataloader.add_source(
            Needle.Pointer,
            Bonfire.Common.Needles.dataloader(ctx)
          )
          |> Dataloader.add_source(
            :user_interactions,
            Bonfire.Social.API.UserInteractionsDataloader.data()
          )
          |> Dataloader.add_source(
            :follow_counts,
            Bonfire.Me.API.FollowCountsDataloader.data()
          )
          |> Dataloader.add_source(
            :visibility,
            Bonfire.Boundaries.API.VisibilityDataloader.data()
          )
          |> Dataloader.add_source(
            :poll_vote_state,
            Bonfire.Poll.API.VoteStateDataloader.data()
          )
          |> Dataloader.add_source(
            :status_counts,
            Bonfire.Posts.API.StatusCountsDataloader.data()
          )
          |> Dataloader.add_source(
            :settings,
            Bonfire.Me.API.SettingsDataloader.data()
          )
          |> Dataloader.add_source(
            :characters,
            Bonfire.Me.API.CharactersDataloader.data()
          )

        Map.put(ctx, :loader, loader)
      end

      def plugins do
        [
          Absinthe.Middleware.Async,
          Absinthe.Middleware.Batch,
          Absinthe.Middleware.Dataloader
        ] ++
          Absinthe.Plugin.defaults()
      end

      def middleware(middleware, field, object) do
        # [{Bonfire.API.GraphQL.Middleware.Debug, :start}] ++
        # root fields need a login unless marked `meta public: true`
        Bonfire.API.GraphQL.Middleware.EnsureAuthorizedAPIClient.middleware(
          middleware,
          field,
          object
        ) ++ [CollapseErrors]
      end

      import_types(Absinthe.Type.Custom)

      import_sdl(path: Path.join(__DIR__, "util.gql"))

      import_types(Bonfire.API.GraphQL.JSON)
      import_types(Bonfire.API.GraphQL.Cursor)

      import_types(Bonfire.API.GraphQL.CommonSchema)

      # ValueFlows' connections follow vf-graphql's `PageInfo`, which has `totalCount` and `pageLimit` besides the fields of Relay's `PageInfo`. Relay connections elsewhere leave them null.
      extend object :page_info do
        field(:total_count, :integer)
        field(:page_limit, :integer)
      end

      # Extension Modules
      import_types(Bonfire.Me.API.GraphQL)
      import_types(Bonfire.Social.API.GraphQL)
      # import_types(Bonfire.Social.Events.API.GraphQL)
      # TODO: how to modularise: an extension's types only when it is there (bonfire_gatherings may not be in a flavour's deps, and the schema then fails to compile)
      # import_types(Bonfire.Gatherings.API.APActivityEventsGraphQL)
      import_types(Bonfire.Social.Graph.API.GraphQL)
      import_types(Bonfire.Notify.API.GraphQL)
      import_types(Bonfire.Federate.ActivityPub.API.GraphQL)

      import_types(Bonfire.Files.API.GraphQL)

      import_types(Bonfire.Poll.API.GraphQL)
      import_types(Bonfire.Messages.API.GraphQL)

      # import_types(CommonsPub.Locales.GraphQL.Schema)

      import_types(Bonfire.Boundaries.API.GraphQL)

      import_types(Bonfire.Tag.GraphQL.TagSchema)
      import_types(Bonfire.Classify.GraphQL.ClassifySchema)

      # import_types(Bonfire.Quantify.Units.GraphQL)
      import_types(Bonfire.Geolocate.GraphQL)

      # import_types(Bonfire.ValueFlows.API.Schema)
      # import_types(Bonfire.ValueFlows.API.Schema.Subscriptions)

      # import_types(Bonfire.ValueFlows.API.Schema.Observe)

      import_types(Bonfire.Search.API.GraphQL)

      query do
        # import_fields(:common_queries)

        # Extension Modules
        import_fields(:me_queries)
        import_fields(:social_queries)
        # TODO: how to modularise (with the events types above)
        # import_fields(:events_queries)
        import_fields(:notify_queries)
        import_fields(:federation_queries)
        import_fields(:search_queries)

        import_fields(:files_queries)

        import_fields(:poll_queries)
        import_fields(:messages_queries)

        # import_fields(:profile_queries)
        # import_fields(:character_queries)
        # import_fields(:organisations_queries)

        import_fields(:boundaries_queries)

        import_fields(:tag_queries)
        import_fields(:classify_queries)

        # import_fields(:locales_queries)

        # import_fields(:measurement_query)
        import_fields(:geolocation_query)

        # ValueFlows
        # import_fields(:value_flows_query)
        # import_fields(:value_flows_extra_queries)

        # import_fields(:valueflows_observe_queries)
      end

      mutation do
        import_fields(:common_mutations)

        # Extension Modules
        import_fields(:me_mutations)
        import_fields(:social_mutations)
        import_fields(:notify_mutations)

        import_fields(:files_mutations)

        import_fields(:poll_mutations)

        import_fields(:boundaries_mutations)

        import_fields(:tag_mutations)
        import_fields(:classify_mutations)

        import_fields(:geolocation_mutation)
        # import_fields(:measurement_mutation)

        # ValueFlows

        # import_fields(:value_flows_mutation)

        # import_fields(:valueflows_observe_mutations)
      end

      subscription do
        import_fields(:social_subscriptions)
      end

      @doc """
      hydrate SDL schema with resolvers
      """
      def hydrate(%Absinthe.Blueprint{}, _) do
        SchemaUtils.hydrations_merge([
          Bonfire.Geolocate.GraphQL.Hydration,
          Bonfire.Quantify.GraphQL.Hydration
          # ValueFlows.Hydration,
          # ValueFlows.Observe.Hydration
        ])
      end

      # hydrations fallback
      def hydrate(_node, _ancestors) do
        []
      end

      union :any_character do
        description(
          "Any type of character (eg. Category, Thread, Geolocation, etc), actor (eg. User/Person), or agent (eg. Organisation)"
        )

        # TODO: autogenerate from extensions
        # types(SchemaUtils.context_types)

        types([
          # :community,
          # :collection,
          :user,
          # :organisation,
          # :group,
          # :topic,
          :category
          # :spatial_thing
        ])

        resolve_type(&schema_to_api_type/2)
      end

      union :any_object do
        description("Any type of known object")

        # TODO: autogenerate from extensions or pointers
        # types(SchemaUtils.context_types)

        types([
          :post,
          :poll,
          # TODO: how to modularise (with the events types above)
          # :event,
          :user,
          # :organisation,
          # :group,
          # :topic,
          :category,
          :media,
          :tag,
          # :spatial_thing
          :other
        ])

        resolve_type(&schema_to_api_type/2)
      end

      union :any_context do
        description("Any type of known object")

        # TODO: autogenerate from extensions or pointers
        # types(SchemaUtils.context_types)

        types([
          # :community,
          # :collection,
          # :comment,
          # :flag,
          :activity,
          :post,
          :poll,
          :message,
          # TODO: how to modularise (with the events types above)
          # :event,
          :user,
          # :organisation,
          # :group,
          # :topic,
          :category,
          :media,
          :tag,
          # :spatial_thing
          :boost,
          :like,
          :follow,
          :other
        ])

        resolve_type(&schema_to_api_type/2)
      end

      def schema_to_api_type(object, _ \\ nil) do
        maybe_schema_to_api_type(object) ||
          schema_to_api_type_fallback(object)
      end

      def maybe_schema_to_api_type(%Bonfire.Data.Social.APActivity{} = ap_activity),
        do: ap_activity_api_type(ap_activity)

      def maybe_schema_to_api_type(%struct{}), do: maybe_schema_to_api_type(struct)

      def maybe_schema_to_api_type(struct) do
        case struct do
          Bonfire.Data.Identity.User ->
            :user

          Bonfire.Data.Social.Post ->
            :post

          Bonfire.Data.Social.Activity ->
            :activity

          Bonfire.Data.Social.Follow ->
            :follow

          Bonfire.Data.Social.Boost ->
            :boost

          Bonfire.Data.Social.Like ->
            :like

          Bonfire.Data.SharedUser ->
            :organisation

          Bonfire.Geolocate.Geolocation ->
            :spatial_thing

          Bonfire.Classify.Category ->
            :category

          Bonfire.Poll.Question ->
            :poll

          Bonfire.Data.Social.Message ->
            :message

          Bonfire.Tag ->
            :tag

          Bonfire.Files.Media ->
            :media

          Bonfire.Data.Social.APActivity ->
            :other

          _ ->
            nil
        end
      end

      # TODO: how to modularise (with the events types above); an event is resolved by the clauses below meanwhile
      # defp ap_activity_api_type(%{json: %{"object" => %{"type" => "Event"}}}), do: :event
      # defp ap_activity_api_type(%{json: %{"type" => "Event"}}), do: :event
      defp ap_activity_api_type(_), do: :other

      def schema_to_api_type_fallback(object, type_match_fun \\ &maybe_schema_to_api_type/1) do
        # the schema, which `maybe_schema_to_api_type/1` matches on (a category pointer is otherwise `:group`, which resolves to no API type)
        case Bonfire.Common.Types.object_type_schema(object) do
          type when is_atom(type) and not is_nil(type) ->
            debug(type, "any_context: object type recognised :-)")

            type_match_fun.(type) ||
              (
                warn(object, "any_context: no API type is defined for schema type #{inspect(type)}, you need to add it to the graphql schema module")
                nil
              )

          _ ->
            warn(object, "any_context: object resolved to an unknown type")
            :other
        end
      end
    end
  end
end
